"""chillboyzclub web sign-in API.

Runs as an AWS Lambda behind an API Gateway HTTP API and talks to the
chillboyzclub Cognito user pool. The session is a signed, HttpOnly cookie
carrying the Cognito refresh token, so nothing is stored server-side.

Routes (all under /api/club):
  GET  /api/club            -> {configured, signedIn, email}
  POST /api/club/signup     -> {next: "confirm", email, sentTo}
  POST /api/club/confirm    -> {next: "signin", email}
  POST /api/club/resend     -> {next: "confirm", email, sentTo}
  POST /api/club/signin     -> {next: "done", configured, signedIn, email}
  POST /api/club/signout    -> {configured, signedIn: false, email: ""}
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import re
import time

import boto3
from botocore.exceptions import ClientError

REGION = os.environ.get("REGION") or os.environ.get("AWS_REGION") or "us-east-2"
USER_POOL_ID = os.environ["USER_POOL_ID"]
CLIENT_ID = os.environ["CLIENT_ID"]
SESSION_SECRET = os.environ["SESSION_SECRET"].encode()
ALLOWED_ORIGINS = {
    origin.strip().rstrip("/")
    for origin in (os.environ.get("ALLOWED_ORIGINS") or "").split(",")
    if origin.strip()
}
COOKIE_NAME = "cbc_session"
SESSION_SECONDS = 30 * 24 * 60 * 60

_client = boto3.client("cognito-idp", region_name=REGION)

MESSAGES = {
    "UsernameExistsException": "There's already an account with that email. Sign in instead.",
    "InvalidPasswordException": "Use at least 10 characters, including a lowercase letter and a number.",
    "InvalidParameterException": "Check the email address and password.",
    "CodeMismatchException": "That code isn't right. Check the email and try again.",
    "ExpiredCodeException": "That code has expired. Send a new one.",
    "NotAuthorizedException": "Email or password is wrong.",
    "UserNotFoundException": "Email or password is wrong.",
    "LimitExceededException": "Too many tries. Wait a few minutes and try again.",
    "TooManyRequestsException": "Too many tries. Wait a few minutes and try again.",
    "TooManyFailedAttemptsException": "Too many tries. Wait a few minutes and try again.",
    "CodeDeliveryFailureException": "We couldn't send the code. Try again in a little while.",
}


class ApiFault(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message


def _b64(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")


def _unb64(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def _sign(payload: dict) -> str:
    raw = _b64(json.dumps(payload, separators=(",", ":")).encode())
    sig = _b64(hmac.new(SESSION_SECRET, raw.encode(), hashlib.sha256).digest())
    return raw + "." + sig


def _read(token: str) -> dict | None:
    try:
        raw, sig = token.split(".", 1)
    except ValueError:
        return None
    expected = _b64(hmac.new(SESSION_SECRET, raw.encode(), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, expected):
        return None
    try:
        payload = json.loads(_unb64(raw))
    except Exception:
        return None
    if not isinstance(payload, dict) or float(payload.get("exp") or 0) < time.time():
        return None
    return payload


def _session_cookie(refresh_token: str, email: str) -> str:
    token = _sign({
        "rt": refresh_token,
        "email": email,
        "iat": int(time.time()),
        "exp": int(time.time()) + SESSION_SECONDS,
    })
    return (
        f"{COOKIE_NAME}={token}; Path=/; HttpOnly; Secure; SameSite=Lax; "
        f"Max-Age={SESSION_SECONDS}"
    )


def _clear_cookie() -> str:
    return f"{COOKIE_NAME}=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0"


def _cors(origin: str) -> dict:
    if origin and origin.rstrip("/") in ALLOWED_ORIGINS:
        return {
            "Access-Control-Allow-Origin": origin,
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Max-Age": "600",
            "Vary": "Origin",
        }
    return {}


def _reply(status: int, payload: dict | None, origin: str, cookie: str | None = None) -> dict:
    headers = {"Content-Type": "application/json", "Cache-Control": "no-store", **_cors(origin)}
    if cookie:
        headers["Set-Cookie"] = cookie
    return {
        "statusCode": status,
        "headers": headers,
        "body": json.dumps(payload) if payload is not None else "",
    }


def _cookie_value(headers: dict) -> str:
    for part in (headers.get("cookie") or "").split(";"):
        name, _, value = part.strip().partition("=")
        if name == COOKIE_NAME and value:
            return value
    return ""


def _email(value) -> str:
    email = str(value or "").strip().lower()
    if len(email) > 254 or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise ApiFault(400, "Enter a valid email address.")
    return email


def _password(value) -> str:
    password = str(value or "")
    if len(password) < 10 or not re.search(r"[a-z]", password) or not re.search(r"[0-9]", password):
        raise ApiFault(400, "Use at least 10 characters, including a lowercase letter and a number.")
    return password


def _claims(id_token: str) -> dict:
    try:
        part = id_token.split(".")[1]
        return json.loads(_unb64(part))
    except Exception:
        return {}


def _fault(exc: ClientError) -> ApiFault:
    code = str(exc.response.get("Error", {}).get("Code") or "").split(":")[-1]
    message = MESSAGES.get(code, "Something went wrong with your account. Try again.")
    if code == "NotAuthorizedException" and "disabled" in str(
        exc.response.get("Error", {}).get("Message") or ""
    ).lower():
        message = "This account has been disabled."
    status = 429 if code in {"LimitExceededException", "TooManyRequestsException", "TooManyFailedAttemptsException"} else 401 if code == "NotAuthorizedException" else 400
    return ApiFault(status, message)


def _signed_in(headers: dict) -> dict | None:
    token = _cookie_value(headers)
    return _read(token) if token else None


def _get_client() -> dict:
    return boto3.client("cognito-idp", region_name=REGION)


def _signup(data: dict) -> dict:
    email = _email(data.get("email"))
    password = _password(data.get("password"))
    try:
        result = _client.sign_up(
            ClientId=CLIENT_ID,
            Username=email,
            Password=password,
            UserAttributes=[{"Name": "email", "Value": email}],
        )
    except ClientError as exc:
        raise _fault(exc) from exc
    sent = str((result.get("CodeDeliveryDetails") or {}).get("Destination") or "")
    return {"next": "confirm", "email": email, "sentTo": sent}


def _confirm(data: dict) -> dict:
    email = _email(data.get("email"))
    code = re.sub(r"\s+", "", str(data.get("code") or ""))
    if not re.fullmatch(r"\d{4,10}", code):
        raise ApiFault(400, "Enter the code from the email.")
    try:
        _client.confirm_sign_up(ClientId=CLIENT_ID, Username=email, ConfirmationCode=code)
    except ClientError as exc:
        raise _fault(exc) from exc
    return {"next": "signin", "email": email}


def _resend(data: dict) -> dict:
    email = _email(data.get("email"))
    try:
        result = _client.resend_confirmation_code(ClientId=CLIENT_ID, Username=email)
    except ClientError as exc:
        raise _fault(exc) from exc
    sent = str((result.get("CodeDeliveryDetails") or {}).get("Destination") or "")
    return {"next": "confirm", "email": email, "sentTo": sent}


def _signin(data: dict) -> tuple[dict, str]:
    email = _email(data.get("email"))
    password = str(data.get("password") or "")
    if not password:
        raise ApiFault(400, "Enter your password.")
    try:
        result = _client.initiate_auth(
            ClientId=CLIENT_ID,
            AuthFlow="USER_PASSWORD_AUTH",
            AuthParameters={"USERNAME": email, "PASSWORD": password},
        )
    except ClientError as exc:
        code = str(exc.response.get("Error", {}).get("Code") or "")
        if code == "UserNotConfirmedException":
            try:
                _client.resend_confirmation_code(ClientId=CLIENT_ID, Username=email)
            except ClientError:
                pass
            return {"next": "confirm", "email": email, "sentTo": ""}, ""
        raise _fault(exc) from exc
    auth = result.get("AuthenticationResult") or {}
    refresh = str(auth.get("RefreshToken") or "")
    if not refresh:
        raise ApiFault(502, "Couldn't finish signing in. Try again.")
    email_out = str(_claims(str(auth.get("IdToken") or "")).get("email") or email)
    return {"next": "done", "configured": True, "signedIn": True, "email": email_out}, _session_cookie(refresh, email_out)


def _signout(headers: dict) -> dict:
    session = _signed_in(headers)
    if session and session.get("rt"):
        try:
            _client.revoke_token(Token=session["rt"], ClientId=CLIENT_ID)
        except ClientError:
            pass
    return {"configured": True, "signedIn": False, "email": ""}


def handler(event, context):  # noqa: ARG001 - Lambda signature
    headers = {str(key).lower(): value for key, value in (event.get("headers") or {}).items()}
    # HTTP APIs (payload 2.0) lift the Cookie header into event.cookies.
    if not headers.get("cookie") and event.get("cookies"):
        headers["cookie"] = "; ".join(str(c) for c in event["cookies"])
    origin = headers.get("origin") or ""
    method = ((event.get("requestContext") or {}).get("http") or {}).get("method") or event.get("httpMethod") or "GET"
    path = (event.get("rawPath") or event.get("path") or "/").rstrip("/") or "/"

    if method == "OPTIONS":
        response = _reply(204, None, origin)
        return response

    try:
        if method == "GET" and path == "/api/club":
            session = _signed_in(headers)
            return _reply(200, {
                "configured": True,
                "signedIn": bool(session),
                "email": str((session or {}).get("email") or ""),
            }, origin)

        if method != "POST":
            raise ApiFault(405, "Method not allowed.")

        raw = event.get("body") or ""
        if event.get("isBase64Encoded"):
            raw = base64.b64decode(raw).decode()
        try:
            data = json.loads(raw or "{}")
        except json.JSONDecodeError as exc:
            raise ApiFault(400, "Expected JSON.") from exc
        if not isinstance(data, dict):
            raise ApiFault(400, "Expected an object.")

        if path == "/api/club/signup":
            return _reply(200, _signup(data), origin)
        if path == "/api/club/confirm":
            return _reply(200, _confirm(data), origin)
        if path == "/api/club/resend":
            return _reply(200, _resend(data), origin)
        if path == "/api/club/signin":
            payload, cookie = _signin(data)
            return _reply(200, payload, origin, cookie)
        if path == "/api/club/signout":
            return _reply(200, _signout(headers), origin, _clear_cookie())
        raise ApiFault(404, "Not found.")
    except ApiFault as exc:
        return _reply(exc.status, {"error": exc.message}, origin)
    except Exception:
        return _reply(500, {"error": "Something went wrong. Try again."}, origin)
