#!/usr/bin/env python3
"""Mint a local-development Supabase user access token (HS256).

Reads the local JWT secret from `supabase status -o json` (or
`SUPABASE_JWT_SECRET`) so you can call local PostgREST RPCs and Edge Functions
as any seeded auth user without waiting for an email OTP.

Usage:
  python3 scripts/mint-local-jwt.py <user_id> [--email EMAIL] [--ttl 3600]
  python3 scripts/mint-local-jwt.py --email demo@streak.local --resolve
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import subprocess
import sys
import time
import uuid
from pathlib import Path


def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def load_local_status() -> dict:
    try:
        out = subprocess.check_output(
            ["supabase", "status", "-o", "json"],
            stderr=subprocess.DEVNULL,
            text=True,
        )
        return json.loads(out)
    except Exception:
        return {}


def resolve_user_id(email: str) -> str:
    status = load_local_status()
    service_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY") or status.get(
        "SERVICE_ROLE_KEY", ""
    )
    api_url = os.environ.get("SUPABASE_URL") or status.get("API_URL", "")
    if not service_key or not api_url:
        raise SystemExit("Could not resolve SUPABASE_SERVICE_ROLE_KEY / API_URL.")
    import urllib.request

    for page in range(1, 51):
        req = urllib.request.Request(
            f"{api_url.rstrip('/')}/auth/v1/admin/users?page={page}&per_page=100",
            headers={"apikey": service_key, "Authorization": f"Bearer {service_key}"},
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            body = json.load(resp)
        users = body.get("users", body if isinstance(body, list) else [])
        if not users:
            break
        for user in users:
            if (user.get("email") or "").lower() == email.lower():
                return user["id"]
        if len(users) < 100:
            break
    raise SystemExit(f"No auth user found for email: {email}")


def mint_jwt(
    secret: str,
    user_id: str,
    *,
    email: str | None = None,
    ttl_seconds: int = 3600,
    is_anonymous: bool = False,
) -> str:
    now = int(time.time())
    header = {"alg": "HS256", "typ": "JWT"}
    payload: dict = {
        "aud": "authenticated",
        "exp": now + ttl_seconds,
        "iat": now,
        "iss": "supabase-local",
        "role": "authenticated",
        "sub": user_id,
    }
    if email:
        payload["email"] = email
    if is_anonymous:
        payload["is_anonymous"] = True
    header_b64 = b64url(json.dumps(header, separators=(",", ":")).encode())
    payload_b64 = b64url(json.dumps(payload, separators=(",", ":")).encode())
    signing_input = f"{header_b64}.{payload_b64}"
    sig = hmac.new(secret.encode("utf-8"), signing_input.encode("utf-8"), hashlib.sha256).digest()
    return f"{signing_input}.{b64url(sig)}"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("user_id", nargs="?", help="auth.users.id UUID")
    parser.add_argument("--email", help="Resolve user_id by email (or include claim)")
    parser.add_argument("--resolve", action="store_true", help="Resolve user_id from --email")
    parser.add_argument("--ttl", type=int, default=3600, help="Token lifetime in seconds")
    parser.add_argument("--anonymous", action="store_true", help="Mark token as anonymous")
    args = parser.parse_args()

    status = load_local_status()
    secret = os.environ.get("SUPABASE_JWT_SECRET") or status.get("JWT_SECRET", "")
    if not secret:
        print(
            "Could not find local JWT_SECRET. Run `supabase status` or set SUPABASE_JWT_SECRET.",
            file=sys.stderr,
        )
        sys.exit(1)

    user_id = args.user_id
    if args.resolve or (not user_id and args.email):
        if not args.email:
            parser.error("--resolve requires --email")
        user_id = resolve_user_id(args.email)
    if not user_id:
        parser.error("user_id or --email is required")

    token = mint_jwt(secret, user_id, email=args.email, ttl_seconds=args.ttl, is_anonymous=args.anonymous)
    print(token)


if __name__ == "__main__":
    main()
