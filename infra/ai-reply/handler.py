"""chillboyzclub AI replies. Per day: paid DAILY_CAP, trial TRIAL_DAILY_CAP, everyone else FREE_DAILY_CAP (0).

API Gateway's JWT authorizer has already checked the Cognito ID token before
this runs. The model is called with this function's IAM role, so no AI or AWS
key ever ships in the app. To cut someone off: remove them from the "paid"
group or disable them in Cognito. To cut everyone off: set DailyCap to 0.

POST /api/ai/reply  {messages: [{role, content}], prompt?}  ->  {reply, left}
"""

from __future__ import annotations

import base64
import json
import os
import time

import boto3
from botocore.exceptions import ClientError

REGION = os.environ.get("REGION") or os.environ.get("AWS_REGION") or "us-east-2"
MODEL_ID = os.environ["MODEL_ID"]
TABLE = os.environ["USAGE_TABLE"]
DAILY_CAP = int(os.environ.get("DAILY_CAP") or "300")
FREE_DAILY_CAP = int(os.environ.get("FREE_DAILY_CAP") or "0")
TRIAL_DAILY_CAP = int(os.environ.get("TRIAL_DAILY_CAP") or "15")
TRIAL_GROUP = os.environ.get("TRIAL_GROUP") or "trial"
INTRO_DAILY_CAP = int(os.environ.get("INTRO_DAILY_CAP") or "10")
INTRO_SECONDS = int(float(os.environ.get("INTRO_HOURS") or "24") * 3600)
USER_POOL_ID = os.environ.get("USER_POOL_ID") or ""
PAID_GROUP = os.environ.get("PAID_GROUP") or "paid"

DEFAULT_PROMPT = (
    "You are writing a short reply on behalf of a user in a casual gay "
    "cruising/hookup chat app. Messages marked assistant are ones the user "
    "has already sent; messages marked user are from the other person. "
    "Reply naturally, briefly, and conversationally. Keep it under 200 "
    "characters. Avoid explicit sexual content, contact details, promises "
    "to meet, or anything that sounds robotic. If the last incoming message "
    "is only a photo, react to it briefly."
)

_bedrock = boto3.client("bedrock-runtime", region_name=REGION)
_ddb = boto3.client("dynamodb", region_name=REGION)
_cognito = boto3.client("cognito-idp", region_name=REGION)
_created: dict[str, float] = {}


def _in_intro(claims: dict) -> bool:
    """New members get INTRO_HOURS of AI (INTRO_DAILY_CAP a day) from sign-up."""
    username = str(claims.get("cognito:username") or "")
    if not username or not USER_POOL_ID:
        return False
    if username not in _created:
        try:
            when = _cognito.admin_get_user(UserPoolId=USER_POOL_ID, Username=username)["UserCreateDate"]
            _created[username] = when.timestamp()
        except Exception:
            return False
    return time.time() < _created[username] + INTRO_SECONDS


def _out(status: int, body: dict) -> dict:
    return {"statusCode": status, "headers": {"Content-Type": "application/json"}, "body": json.dumps(body)}


def _groups(claims: dict) -> list[str]:
    raw = claims.get("cognito:groups") or ""
    if isinstance(raw, list):
        return [str(g) for g in raw]
    # HTTP API passes list claims as "[a b]".
    return [g for g in str(raw).strip("[]").replace(",", " ").split() if g]


def _count_one(sub: str, cap: int) -> int:
    """Add one to today's count; raises when the member is at the cap."""
    day = time.strftime("%Y-%m-%d", time.gmtime())
    result = _ddb.update_item(
        TableName=TABLE,
        Key={"member": {"S": sub}, "day": {"S": day}},
        UpdateExpression="ADD replies :one SET expiresAt = :ttl",
        ConditionExpression="attribute_not_exists(replies) OR replies < :cap",
        ExpressionAttributeValues={
            ":one": {"N": "1"},
            ":cap": {"N": str(cap)},
            ":ttl": {"N": str(int(time.time()) + 3 * 86400)},
        },
        ReturnValues="UPDATED_NEW",
    )
    return int(result["Attributes"]["replies"]["N"])


def handler(event, _context):
    claims = (((event.get("requestContext") or {}).get("authorizer") or {}).get("jwt") or {}).get("claims") or {}
    sub = str(claims.get("sub") or "")
    if not sub or claims.get("token_use") not in (None, "id"):
        return _out(401, {"error": "Sign in to your chillboyzclub account again."})
    groups = _groups(claims)
    paid = PAID_GROUP in groups
    if paid:
        cap = DAILY_CAP
    elif TRIAL_GROUP in groups:
        cap = TRIAL_DAILY_CAP
    elif _in_intro(claims):
        cap = INTRO_DAILY_CAP
    else:
        cap = FREE_DAILY_CAP
    if cap <= 0:
        return _out(402, {"error": "AI Reply is part of chillboyzclub paid. Upgrade in Settings to keep using it."})
    try:
        raw = event.get("body") or "{}"
        if event.get("isBase64Encoded"):
            raw = base64.b64decode(raw).decode()
        body = json.loads(raw)
    except (ValueError, UnicodeDecodeError):
        return _out(400, {"error": "Bad request."})
    turns = []
    for m in (body.get("messages") or [])[-20:]:
        if not isinstance(m, dict):
            continue
        text = str(m.get("content") or "").strip()[:2000]
        if text:
            turns.append({"role": "assistant" if m.get("role") == "assistant" else "user", "content": [{"text": text}]})
    # Bedrock needs user first and alternating roles.
    merged: list[dict] = []
    for t in turns:
        if merged and merged[-1]["role"] == t["role"]:
            merged[-1]["content"][0]["text"] += "\n" + t["content"][0]["text"]
        else:
            merged.append(t)
    while merged and merged[0]["role"] != "user":
        merged.pop(0)
    if not merged:
        return _out(400, {"error": "Nothing to reply to yet."})
    if merged[-1]["role"] != "user":
        merged.append({"role": "user", "content": [{"text": "(Write the next message from the user's side.)"}]})
    prompt = str(body.get("prompt") or "").strip()[:2000] or DEFAULT_PROMPT
    try:
        used = _count_one(sub, cap)
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
            if not paid:
                return _out(402, {"error": f"You've used today's {cap} AI replies. Upgrade for 300 a day, or wait until midnight UTC."})
            return _out(429, {"error": "You've reached today's AI Reply limit. It resets at midnight UTC."})
        raise
    try:
        result = _bedrock.converse(
            modelId=MODEL_ID,
            system=[{"text": prompt}],
            messages=merged,
            inferenceConfig={"maxTokens": 256, "temperature": 0.75},
        )
    except ClientError:
        return _out(502, {"error": "chillboyzclub AI is busy. Try again in a moment."})
    parts = result["output"]["message"]["content"]
    reply = "".join(p.get("text", "") for p in parts if isinstance(p, dict)).strip()
    if not reply:
        return _out(502, {"error": "The model returned an empty reply."})
    return _out(200, {"reply": reply[:2000], "left": max(0, cap - used)})
