"""chillboyzclub members' chat: one group room plus private messages with the owner.

Every route needs a member ID token (API Gateway JWT authorizer). The owner is the
member whose verified email is OWNER_EMAIL; they see every private thread and can
delete messages or ban members from the chat.

Table layout (PK room, SK ts):
  room "group"         ts "<ms>#<rand>"  message in the group chat
  room "dm#<sub>"      ts "<ms>#<rand>"  private thread between member <sub> and the owner
  room "profile"       ts "<sub>"        nickname, photo (data URL), banned, last DM summary

GET  /api/chat/me
GET  /api/chat/messages?room=group|dm[&member=<sub>][&after=<ts>]
POST /api/chat/messages     {room, text, member?}
GET  /api/chat/profiles?ids=a,b
POST /api/chat/profile      {name?, photo?}
GET  /api/chat/inbox        (owner)
POST /api/chat/moderate     (owner) {action: delete|ban|unban, room?, ts?, member?}
"""

from __future__ import annotations

import base64
import json
import os
import re
import secrets
import time

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

REGION = os.environ.get("REGION") or os.environ.get("AWS_REGION") or "us-east-2"
TABLE = boto3.resource("dynamodb", region_name=REGION).Table(os.environ["CHAT_TABLE"])
OWNER_EMAIL = (os.environ.get("OWNER_EMAIL") or "").strip().lower()
MAX_TEXT = 1000
MAX_PHOTO = 150_000
NAME_RE = re.compile(r"^[\w .'\-]{2,24}$", re.UNICODE)
SUB_RE = re.compile(r"^[0-9a-f-]{36}$")
TS_RE = re.compile(r"^\d{13}#[0-9a-f]{8}$")
PHOTO_RE = re.compile(r"^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$")


class Fault(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status, self.message = status, message


def _out(status: int, body: dict) -> dict:
    return {"statusCode": status, "headers": {"Content-Type": "application/json"}, "body": json.dumps(body)}


def _who(event: dict) -> dict:
    claims = (((event.get("requestContext") or {}).get("authorizer") or {}).get("jwt") or {}).get("claims") or {}
    sub = str(claims.get("sub") or "")
    if not SUB_RE.match(sub):
        raise Fault(401, "Sign in to your chillboyzclub account again.")
    email = str(claims.get("email") or "").lower()
    verified = str(claims.get("email_verified")).lower() == "true"
    return {"sub": sub, "owner": bool(OWNER_EMAIL) and verified and email == OWNER_EMAIL}


def _body(event: dict) -> dict:
    raw = event.get("body") or "{}"
    if event.get("isBase64Encoded"):
        raw = base64.b64decode(raw).decode()
    try:
        data = json.loads(raw)
    except ValueError:
        raise Fault(400, "Bad request.")
    return data if isinstance(data, dict) else {}


OWNER_NAME = "chillboyzclub"


def _profile(sub: str, owner: bool = False) -> dict:
    item = TABLE.get_item(Key={"room": "profile", "ts": sub}).get("Item") or {}
    if owner and not item.get("name"):
        item["name"] = OWNER_NAME
    return item


def _owner_sub() -> str:
    item = TABLE.get_item(Key={"room": "meta", "ts": "owner"}).get("Item") or {}
    return str(item.get("sub") or "")


def _room(who: dict, room: str, member: str) -> str:
    if room == "group":
        return "group"
    if room == "dm":
        if who["owner"]:
            if not SUB_RE.match(member or ""):
                raise Fault(400, "Pick a conversation.")
            return "dm#" + member
        return "dm#" + who["sub"]
    raise Fault(400, "Unknown room.")


def _public(item: dict) -> dict:
    return {
        "ts": item["ts"],
        "from": item.get("sender", ""),
        "name": item.get("name", ""),
        "text": "" if item.get("deleted") else item.get("text", ""),
        "deleted": bool(item.get("deleted")),
        "owner": bool(item.get("fromOwner")),
        "at": int(item["ts"][:13]),
    }


def me(who: dict) -> dict:
    if who["owner"] and _owner_sub() != who["sub"]:
        TABLE.put_item(Item={"room": "meta", "ts": "owner", "sub": who["sub"]})
    prof = _profile(who["sub"], who["owner"])
    return {
        "sub": who["sub"],
        "name": prof.get("name", ""),
        "hasPhoto": bool(prof.get("photo")),
        "owner": who["owner"],
        "banned": bool(prof.get("banned")),
        "ownerSub": _owner_sub(),
    }


def messages(who: dict, q: dict) -> dict:
    room = _room(who, str(q.get("room") or "group"), str(q.get("member") or ""))
    after = str(q.get("after") or "")
    if after and TS_RE.match(after):
        res = TABLE.query(KeyConditionExpression=Key("room").eq(room) & Key("ts").gt(after), Limit=200)
        items = res.get("Items", [])
    else:
        res = TABLE.query(KeyConditionExpression=Key("room").eq(room), ScanIndexForward=False, Limit=100)
        items = list(reversed(res.get("Items", [])))
    if who["owner"] and room.startswith("dm#"):
        TABLE.update_item(
            Key={"room": "profile", "ts": room[3:]},
            UpdateExpression="SET ownerRead = :t",
            ExpressionAttributeValues={":t": int(time.time() * 1000)},
        )
    return {"room": room.split("#")[0], "messages": [_public(i) for i in items]}


def post(who: dict, data: dict) -> dict:
    text = str(data.get("text") or "").strip()
    if not text:
        raise Fault(400, "Write something first.")
    if len(text) > MAX_TEXT:
        raise Fault(400, f"Keep it under {MAX_TEXT} characters.")
    prof = _profile(who["sub"], who["owner"])
    if prof.get("banned") and not who["owner"]:
        raise Fault(403, "You can't post in the chillboyzclub chat.")
    if not prof.get("name"):
        raise Fault(409, "Pick a nickname first.")
    now = int(time.time() * 1000)
    if now - int(prof.get("lastPost") or 0) < 1500:
        raise Fault(429, "Slow down a little.")
    room = _room(who, str(data.get("room") or "group"), str(data.get("member") or ""))
    ts = f"{now:013d}#{secrets.token_hex(4)}"
    item = {"room": room, "ts": ts, "sender": who["sub"], "name": prof["name"], "text": text}
    if who["owner"]:
        item["fromOwner"] = True
    TABLE.put_item(Item=item)
    TABLE.update_item(Key={"room": "profile", "ts": who["sub"]}, UpdateExpression="SET lastPost = :n", ExpressionAttributeValues={":n": now})
    if room.startswith("dm#"):
        TABLE.update_item(
            Key={"room": "profile", "ts": room[3:]},
            UpdateExpression="SET lastDmAt = :n, lastDmText = :t, lastDmOwner = :o",
            ExpressionAttributeValues={":n": now, ":t": text[:120], ":o": who["owner"]},
        )
    return {"message": _public(item)}


def profiles(q: dict) -> dict:
    ids = [i for i in str(q.get("ids") or "").split(",") if SUB_RE.match(i)][:50]
    if not ids:
        return {"profiles": {}}
    res = boto3.client("dynamodb", region_name=REGION).batch_get_item(
        RequestItems={TABLE.name: {"Keys": [{"room": {"S": "profile"}, "ts": {"S": i}} for i in set(ids)],
                                   "ProjectionExpression": "ts, #n, photo", "ExpressionAttributeNames": {"#n": "name"}}}
    )
    out = {}
    for item in res.get("Responses", {}).get(TABLE.name, []):
        out[item["ts"]["S"]] = {"name": item.get("name", {}).get("S", ""), "photo": item.get("photo", {}).get("S", "")}
    return {"profiles": out}


def set_profile(who: dict, data: dict) -> dict:
    sets, values, names = [], {}, {}
    if "name" in data:
        name = re.sub(r"\s+", " ", str(data.get("name") or "")).strip()
        if not NAME_RE.match(name):
            raise Fault(400, "Use 2 to 24 letters, numbers, spaces, dots or dashes.")
        if name.lower().replace(" ", "") in ("chillboyzclub", "admin", "owner", "mod") and not who["owner"]:
            raise Fault(400, "Pick a different nickname.")
        sets.append("#n = :n"); values[":n"] = name; names["#n"] = "name"
    if "photo" in data:
        photo = str(data.get("photo") or "")
        if photo and (len(photo) > MAX_PHOTO or not PHOTO_RE.match(photo)):
            raise Fault(400, "That photo is too large.")
        sets.append("photo = :p"); values[":p"] = photo
    if not sets:
        raise Fault(400, "Nothing to change.")
    kw = {"ExpressionAttributeValues": values}
    if names:
        kw["ExpressionAttributeNames"] = names
    TABLE.update_item(Key={"room": "profile", "ts": who["sub"]}, UpdateExpression="SET " + ", ".join(sets), **kw)
    return me(who)


def inbox(who: dict) -> dict:
    if not who["owner"]:
        raise Fault(403, "Only the owner can see this.")
    items, start = [], None
    while True:
        kw = {"KeyConditionExpression": Key("room").eq("profile")}
        if start:
            kw["ExclusiveStartKey"] = start
        res = TABLE.query(**kw)
        items += [i for i in res.get("Items", []) if i.get("lastDmAt")]
        start = res.get("LastEvaluatedKey")
        if not start:
            break
    items.sort(key=lambda i: int(i["lastDmAt"]), reverse=True)
    return {
        "threads": [
            {
                "member": i["ts"],
                "name": i.get("name", ""),
                "at": int(i["lastDmAt"]),
                "text": i.get("lastDmText", ""),
                "unread": not i.get("lastDmOwner") and int(i.get("ownerRead") or 0) < int(i["lastDmAt"]),
                "banned": bool(i.get("banned")),
            }
            for i in items[:200]
        ]
    }


def moderate(who: dict, data: dict) -> dict:
    if not who["owner"]:
        raise Fault(403, "Only the owner can do that.")
    action = str(data.get("action") or "")
    if action == "delete":
        room = str(data.get("room") or "")
        ts = str(data.get("ts") or "")
        if not (room == "group" or (room.startswith("dm#") and SUB_RE.match(room[3:]))) or not TS_RE.match(ts):
            raise Fault(400, "Unknown message.")
        TABLE.update_item(Key={"room": room, "ts": ts}, UpdateExpression="SET deleted = :d, #t = :e",
                          ExpressionAttributeNames={"#t": "text"}, ExpressionAttributeValues={":d": True, ":e": ""},
                          ConditionExpression="attribute_exists(ts)")
        return {"ok": True}
    if action in ("ban", "unban"):
        member = str(data.get("member") or "")
        if not SUB_RE.match(member) or member == who["sub"]:
            raise Fault(400, "Unknown member.")
        TABLE.update_item(Key={"room": "profile", "ts": member}, UpdateExpression="SET banned = :b",
                          ExpressionAttributeValues={":b": action == "ban"})
        return {"ok": True}
    raise Fault(400, "Unknown action.")


def handler(event, _context):
    try:
        who = _who(event)
        http = (event.get("requestContext") or {}).get("http") or {}
        route = f"{http.get('method', '')} {event.get('rawPath', '')}"
        q = event.get("queryStringParameters") or {}
        if route == "GET /api/chat/me":
            return _out(200, me(who))
        if route == "GET /api/chat/messages":
            return _out(200, messages(who, q))
        if route == "POST /api/chat/messages":
            return _out(200, post(who, _body(event)))
        if route == "GET /api/chat/profiles":
            return _out(200, profiles(q))
        if route == "POST /api/chat/profile":
            return _out(200, set_profile(who, _body(event)))
        if route == "GET /api/chat/inbox":
            return _out(200, inbox(who))
        if route == "POST /api/chat/moderate":
            return _out(200, moderate(who, _body(event)))
        return _out(404, {"error": "Not found."})
    except Fault as f:
        return _out(f.status, {"error": f.message})
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _out(404, {"error": "That message is gone."})
        raise
