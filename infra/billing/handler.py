"""chillboyzclub billing with Lemon Squeezy.

Routes:
  POST /api/billing/webhook   Lemon Squeezy webhooks (signed with X-Signature)
  GET  /api/billing/checkout  ?plan=trial|monthly|lifetime -> {url}     (member ID token)
  GET  /api/billing/status    -> {plan, lifetime, subscription, portalUrl} (member ID token)

Plans are Cognito groups: "trial" (1-week trial, card on file) and "paid"
(monthly or lifetime). The app reads them from the member's ID token.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import urllib.parse

import boto3

REGION = os.environ.get("REGION") or os.environ.get("AWS_REGION") or "us-east-2"
USER_POOL_ID = os.environ["USER_POOL_ID"]
TABLE = os.environ["BILLING_TABLE"]
SECRET_ID = os.environ["SIGNING_SECRET_ID"]
CHECKOUT = {
    "trial": os.environ.get("TRIAL_CHECKOUT_URL") or "",
    "monthly": os.environ.get("MONTHLY_CHECKOUT_URL") or "",
    "lifetime": os.environ.get("LIFETIME_CHECKOUT_URL") or "",
}
PAID, TRIAL = "paid", "trial"
INTRO_SECONDS = int(float(os.environ.get("INTRO_HOURS") or "24") * 3600)
try:
    PAY_ADDRESSES = [a for a in json.loads(os.environ.get("CRYPTO_ADDRESSES") or "[]") if isinstance(a, dict)]
except ValueError:
    PAY_ADDRESSES = []

_cognito = boto3.client("cognito-idp", region_name=REGION)
_ddb = boto3.client("dynamodb", region_name=REGION)
_secrets = boto3.client("secretsmanager", region_name=REGION)
_signing_key: bytes | None = None


def _out(status: int, body: dict) -> dict:
    return {"statusCode": status, "headers": {"Content-Type": "application/json"}, "body": json.dumps(body)}


def _claims(event: dict) -> dict:
    return (((event.get("requestContext") or {}).get("authorizer") or {}).get("jwt") or {}).get("claims") or {}


def _raw_body(event: dict) -> bytes:
    raw = event.get("body") or ""
    return base64.b64decode(raw) if event.get("isBase64Encoded") else raw.encode()


# ----- member records -----

def _load(member: str) -> dict:
    item = _ddb.get_item(TableName=TABLE, Key={"member": {"S": member}}).get("Item") or {}
    return {k: list(v.values())[0] for k, v in item.items()}


def _save(member: str, **fields) -> None:
    names, values, sets = {}, {}, []
    for i, (key, value) in enumerate(fields.items()):
        names[f"#k{i}"] = key
        values[f":v{i}"] = {"BOOL": value} if isinstance(value, bool) else {"S": str(value)}
        sets.append(f"#k{i} = :v{i}")
    _ddb.update_item(
        TableName=TABLE,
        Key={"member": {"S": member}},
        UpdateExpression="SET " + ", ".join(sets),
        ExpressionAttributeNames=names,
        ExpressionAttributeValues=values,
    )


def _find_user(member: str, email: str) -> tuple[str, str]:
    """Cognito username and sub, by the sub passed through checkout, else by email."""
    for attr, value in (("sub", member), ("email", email)):
        if not value or '"' in value:
            continue
        users = _cognito.list_users(UserPoolId=USER_POOL_ID, Filter=f'{attr} = "{value}"', Limit=2).get("Users") or []
        if len(users) == 1:
            user = users[0]
            sub = next((a["Value"] for a in user.get("Attributes", []) if a["Name"] == "sub"), "")
            return user["Username"], sub
    return "", ""


def _set_groups(username: str, want: set[str]) -> None:
    current = {g["GroupName"] for g in _cognito.admin_list_groups_for_user(UserPoolId=USER_POOL_ID, Username=username).get("Groups", [])}
    for group in (PAID, TRIAL):
        if group in want and group not in current:
            _cognito.admin_add_user_to_group(UserPoolId=USER_POOL_ID, Username=username, GroupName=group)
        if group not in want and group in current:
            _cognito.admin_remove_user_from_group(UserPoolId=USER_POOL_ID, Username=username, GroupName=group)


def _apply(username: str, record: dict) -> None:
    status = record.get("subStatus") or ""
    want: set[str] = set()
    if record.get("lifetime") or status in ("active", "past_due"):
        want.add(PAID)
    elif status == "on_trial":
        want.add(TRIAL)
    elif status == "cancelled":
        # Cancelled keeps access until Lemon Squeezy sends "expired".
        want.add(TRIAL if record.get("cancelledFrom") == "on_trial" else PAID)
    _set_groups(username, want)


# ----- webhook -----

def _verify(event: dict, body: bytes) -> bool:
    global _signing_key
    if _signing_key is None:
        _signing_key = _secrets.get_secret_value(SecretId=SECRET_ID)["SecretString"].encode()
    headers = {k.lower(): v for k, v in (event.get("headers") or {}).items()}
    given = headers.get("x-signature") or ""
    expected = hmac.new(_signing_key, body, hashlib.sha256).hexdigest()
    return bool(given) and hmac.compare_digest(given, expected)


def _webhook(event: dict) -> dict:
    body = _raw_body(event)
    if not _verify(event, body):
        return _out(401, {"error": "bad signature"})
    payload = json.loads(body.decode() or "{}")
    meta = payload.get("meta") or {}
    name = str(meta.get("event_name") or "")
    custom = meta.get("custom_data") or {}
    attrs = (payload.get("data") or {}).get("attributes") or {}
    email = str(attrs.get("user_email") or "").strip().lower()
    username, sub = _find_user(str(custom.get("member") or ""), email)
    if not username:
        print(json.dumps({"skip": name, "reason": "no matching member"}))
        return _out(200, {"ok": True, "matched": False})
    record = _load(sub)
    if name.startswith("subscription_") and name not in ("subscription_payment_success", "subscription_payment_failed", "subscription_payment_recovered"):
        status = str(attrs.get("status") or "")
        prev = record.get("subStatus") or ""
        fields = {"subStatus": status, "email": email}
        if status == "on_trial":
            fields["trialUsed"] = True
        if status == "cancelled" and prev != "cancelled":
            fields["cancelledFrom"] = prev
        portal = ((attrs.get("urls") or {}).get("customer_portal")) or ""
        if portal:
            fields["portalUrl"] = portal
        _save(sub, **fields)
    elif name == "order_created" and str(custom.get("plan")) == "lifetime" and attrs.get("status") == "paid":
        _save(sub, lifetime=True, email=email)
    elif name == "order_refunded" and str(custom.get("plan")) == "lifetime":
        _save(sub, lifetime=False)
    else:
        return _out(200, {"ok": True, "ignored": name})
    _apply(username, _load(sub))
    print(json.dumps({"event": name, "member": sub}))
    return _out(200, {"ok": True})


# ----- member routes -----

def _checkout(event: dict) -> dict:
    claims = _claims(event)
    sub, email = str(claims.get("sub") or ""), str(claims.get("email") or "")
    if not sub:
        return _out(401, {"error": "Sign in to your chillboyzclub account again."})
    plan = str((event.get("queryStringParameters") or {}).get("plan") or "trial")
    if plan not in CHECKOUT:
        return _out(400, {"error": "Unknown plan."})
    if plan == "trial" and _load(sub).get("trialUsed") and CHECKOUT["monthly"]:
        plan = "monthly"  # one free trial per member
    base = CHECKOUT[plan]
    if not base:
        return _out(503, {"error": "Checkout isn't open yet. Check back soon."})
    query = urllib.parse.urlencode(
        {"checkout[email]": email, "checkout[custom][member]": sub, "checkout[custom][plan]": plan}
    )
    return _out(200, {"url": base + ("&" if "?" in base else "?") + query, "plan": plan})


def _intro_until(claims: dict) -> int:
    """New members get INTRO_HOURS of the paid features from when they signed up."""
    username = str(claims.get("cognito:username") or "")
    if not username:
        return 0
    try:
        created = _cognito.admin_get_user(UserPoolId=USER_POOL_ID, Username=username)["UserCreateDate"]
    except Exception:
        return 0
    return int(created.timestamp()) + INTRO_SECONDS


def _status(event: dict) -> dict:
    claims = _claims(event)
    sub = str(claims.get("sub") or "")
    if not sub:
        return _out(401, {"error": "Sign in to your chillboyzclub account again."})
    record = _load(sub)
    return _out(
        200,
        {
            "introUntil": _intro_until(claims),
            "pay": [
                {"coin": str(a.get("coin") or "")[:40], "network": str(a.get("network") or "")[:40], "address": str(a.get("address") or "")[:200]}
                for a in PAY_ADDRESSES
                if a.get("address")
            ],
            "lifetime": bool(record.get("lifetime")),
            "subscription": record.get("subStatus") or "",
            "trialUsed": bool(record.get("trialUsed")),
            "portalUrl": record.get("portalUrl") or "",
        },
    )


def handler(event, _context):
    route = str(event.get("routeKey") or "")
    if route == "POST /api/billing/webhook":
        return _webhook(event)
    if route == "GET /api/billing/checkout":
        return _checkout(event)
    if route == "GET /api/billing/status":
        return _status(event)
    return _out(404, {"error": "Not found."})
