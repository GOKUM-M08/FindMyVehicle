"""Supabase JWT verification (asymmetric JWKS) and car-ownership checks.

Verifies user tokens using the project's public signing keys published at:
    {SUPABASE_URL}/auth/v1/.well-known/jwks.json

No shared JWT secret is needed. Signature verification is NEVER skipped:
- Only allowlisted asymmetric algorithms (ES*/RS*/PS*) are accepted from JWKS.
- Algorithm "none" and symmetric HS* tokens are rejected against JWKS keys.
- Token expiration (`exp`) and issuer (`iss`) are strictly verified.
- If the JWKS endpoint cannot be reached or returns invalid data, requests fail
  closed with HTTP 503.
- For offline local pytest/simulator runs only, HS256 is accepted ONLY when
  ALLOW_LOCAL_TEST_STORE=true, SUPABASE_URL is empty, and LOCAL_TEST_AUTH_SECRET
  is explicitly configured.
"""

from __future__ import annotations

import threading
import time
from typing import Any, Optional

import httpx
from fastapi import Header, HTTPException
from jose import JWTError, jwt

import config
from database import supabase
from store import get_store

ALLOWED_ASYMMETRIC_ALGS: frozenset[str] = frozenset(
    {
        "ES256",
        "ES384",
        "ES512",
        "RS256",
        "RS384",
        "RS512",
        "PS256",
        "PS384",
        "PS512",
    }
)

_UNKNOWN_KID_REFRESH_COOLDOWN_SEC = 10.0

_jwks_lock = threading.Lock()
_jwks_cache: list[dict[str, Any]] = []
_jwks_cache_url: str = ""
_jwks_fetched_at: float = 0.0


def get_jwks_url() -> str:
    base = config.SUPABASE_URL.rstrip("/")
    return f"{base}/auth/v1/.well-known/jwks.json"


def get_expected_issuer() -> str:
    base = config.SUPABASE_URL.rstrip("/")
    return f"{base}/auth/v1"


def clear_jwks_cache() -> None:
    """Clear the cached JWKS keys (useful for tests or manual rotation reset)."""
    global _jwks_cache, _jwks_cache_url, _jwks_fetched_at
    with _jwks_lock:
        _jwks_cache = []
        _jwks_cache_url = ""
        _jwks_fetched_at = 0.0


def _fetch_jwks(jwks_url: str) -> list[dict[str, Any]]:
    try:
        with httpx.Client(timeout=config.JWKS_HTTP_TIMEOUT_SECONDS) as client:
            response = client.get(jwks_url)
            response.raise_for_status()
            payload = response.json()
    except Exception:
        raise HTTPException(
            status_code=503,
            detail="Unable to fetch Supabase signing keys to verify token.",
        )

    keys = payload.get("keys") if isinstance(payload, dict) else None
    if not isinstance(keys, list) or not keys:
        raise HTTPException(
            status_code=503,
            detail="Supabase JWKS response contains no valid signing keys.",
        )
    return [k for k in keys if isinstance(k, dict)]


def _get_jwks_keys(jwks_url: str, force_refresh: bool = False) -> list[dict[str, Any]]:
    global _jwks_cache, _jwks_cache_url, _jwks_fetched_at
    now = time.monotonic()

    with _jwks_lock:
        cache_valid = (
            _jwks_cache
            and _jwks_cache_url == jwks_url
            and (now - _jwks_fetched_at) < config.JWKS_CACHE_TTL_SECONDS
        )
        if cache_valid and not force_refresh:
            return list(_jwks_cache)
        if (
            force_refresh
            and _jwks_cache
            and _jwks_cache_url == jwks_url
            and (now - _jwks_fetched_at) < _UNKNOWN_KID_REFRESH_COOLDOWN_SEC
        ):
            return list(_jwks_cache)

    keys = _fetch_jwks(jwks_url)
    with _jwks_lock:
        _jwks_cache = keys
        _jwks_cache_url = jwks_url
        _jwks_fetched_at = time.monotonic()
    return list(keys)


def _select_jwk(keys: list[dict[str, Any]], kid: Optional[str]) -> Optional[dict[str, Any]]:
    if kid:
        for key in keys:
            if key.get("kid") == kid:
                return key
        return None
    if len(keys) == 1:
        return keys[0]
    return None


def _decode_with_jwks(token: str) -> dict[str, Any]:
    try:
        header = jwt.get_unverified_header(token)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token header.")

    alg = str(header.get("alg") or "").strip()
    if alg not in ALLOWED_ASYMMETRIC_ALGS:
        raise HTTPException(
            status_code=401,
            detail="Unsupported or insecure token signing algorithm.",
        )

    kid = header.get("kid")
    if kid is not None:
        kid = str(kid)

    jwks_url = get_jwks_url()
    keys = _get_jwks_keys(jwks_url, force_refresh=False)
    jwk = _select_jwk(keys, kid)

    # Support seamless key rotation: re-fetch JWKS once if kid isn't cached yet.
    if jwk is None and kid:
        keys = _get_jwks_keys(jwks_url, force_refresh=True)
        jwk = _select_jwk(keys, kid)

    if jwk is None:
        raise HTTPException(status_code=401, detail="Signing key not found for token.")

    jwk_alg = jwk.get("alg")
    if jwk_alg and str(jwk_alg) != alg:
        raise HTTPException(status_code=401, detail="Token algorithm does not match signing key.")

    try:
        payload = jwt.decode(
            token,
            jwk,
            algorithms=[alg],
            issuer=get_expected_issuer(),
            options={
                "verify_signature": True,
                "verify_exp": True,
                "verify_iss": True,
                "verify_aud": False,
            },
        )
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")

    return payload


def _decode_with_local_test_secret(token: str) -> dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            config.LOCAL_TEST_AUTH_SECRET,
            algorithms=["HS256"],
            options={
                "verify_signature": True,
                "verify_exp": True,
                "verify_aud": False,
            },
        )
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")
    return payload


def decode_user_token(token: str) -> dict:
    """Decode and strictly verify a Bearer JWT.

    Uses Supabase JWKS asymmetric keys whenever SUPABASE_URL is set.
    """
    if not token:
        raise HTTPException(status_code=401, detail="Missing authentication token.")

    if config.SUPABASE_URL:
        payload = _decode_with_jwks(token)
    elif config.ALLOW_LOCAL_TEST_STORE and config.LOCAL_TEST_AUTH_SECRET:
        payload = _decode_with_local_test_secret(token)
    else:
        raise HTTPException(
            status_code=500,
            detail="SUPABASE_URL is not configured on the server.",
        )

    user_id = payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=401, detail="Token is missing user id.")

    user_meta = payload.get("user_metadata")
    meta_verified = user_meta.get("email_verified") if isinstance(user_meta, dict) else None
    raw_verified = payload.get("email_verified")
    email_verified = (raw_verified is True) or (meta_verified is True)

    return {
        "id": str(user_id),
        "email": str(payload.get("email") or "").strip().lower(),
        "email_verified": email_verified,
        "role": payload.get("role", "authenticated"),
    }


def get_verified_email(user: dict) -> Optional[str]:
    """Return the user's lowercase verified email, or None if unverified.

    When connected to real Supabase, queries auth.admin.get_user_by_id as the
    authoritative source for `email_confirmed_at`.
    In offline local test mode (no SUPABASE_URL), requires explicit
    `email_verified: true` in the signed test token.
    """
    if supabase is not None:
        try:
            res = supabase.auth.admin.get_user_by_id(user["id"])
            auth_user = getattr(res, "user", None)
            confirmed_at = getattr(auth_user, "email_confirmed_at", None)
            email = getattr(auth_user, "email", None)
            if confirmed_at and email:
                return str(email).strip().lower()
            return None
        except Exception:
            return None

    if user.get("email_verified") is True:
        email = str(user.get("email") or "").strip().lower()
        return email or None
    return None


def get_current_user(authorization: Optional[str] = Header(None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Authorization Bearer token required.")
    token = authorization.split(" ", 1)[1].strip()
    return decode_user_token(token)


def require_vehicle_owner(vehicle_id: str, user_id: str) -> dict:
    """Verify the vehicle exists AND belongs strictly to user_id."""
    store = get_store()
    vehicle = store.get_vehicle_by_id(vehicle_id)
    if not vehicle:
        raise HTTPException(status_code=404, detail="Vehicle not found.")
    if str(vehicle.get("owner_id")) != str(user_id):
        raise HTTPException(status_code=403, detail="You do not own this vehicle.")
    return vehicle
