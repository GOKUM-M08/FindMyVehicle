"""Automated tests for asymmetric Supabase JWKS JWT verification.

Generates real EC (ES256) and RSA (RS256) keypairs so signature checks are
exercised end-to-end with zero mocked signature bypasses.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import sys
import time

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa
from fastapi import HTTPException
from jose import jwt

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import auth  # noqa: E402
import config  # noqa: E402

TEST_SUPABASE_URL = "https://example-project.supabase.co"
TEST_ISSUER = f"{TEST_SUPABASE_URL}/auth/v1"


def _b64u_uint(value: int, length: int | None = None) -> str:
    if length is None:
        byte_len = max(1, (value.bit_length() + 7) // 8)
    else:
        byte_len = length
    raw = value.to_bytes(byte_len, "big")
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64u_bytes(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _make_ec_keypair(kid: str = "ec-key-1"):
    private_key = ec.generate_private_key(ec.SECP256R1())
    pub_nums = private_key.public_key().public_numbers()
    priv_pem = private_key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    jwk = {
        "kty": "EC",
        "crv": "P-256",
        "kid": kid,
        "use": "sig",
        "alg": "ES256",
        "x": _b64u_uint(pub_nums.x, 32),
        "y": _b64u_uint(pub_nums.y, 32),
    }
    return priv_pem, jwk


def _make_rsa_keypair(kid: str = "rsa-key-1"):
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    pub_nums = private_key.public_key().public_numbers()
    priv_pem = private_key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    pub_pem = private_key.public_key().public_bytes(
        serialization.Encoding.PEM,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    jwk = {
        "kty": "RSA",
        "kid": kid,
        "use": "sig",
        "alg": "RS256",
        "n": _b64u_uint(pub_nums.n),
        "e": _b64u_uint(pub_nums.e),
    }
    return priv_pem, pub_pem, jwk


def _claims(sub: str = "user-123", iss: str = TEST_ISSUER, exp_offset: int = 3600):
    now = int(time.time())
    return {
        "sub": sub,
        "email": "driver@example.com",
        "role": "authenticated",
        "iss": iss,
        "iat": now,
        "exp": now + exp_offset,
    }


@pytest.fixture(autouse=True)
def setup_jwks_env(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", TEST_SUPABASE_URL)
    monkeypatch.setattr(config, "ALLOW_LOCAL_TEST_STORE", False)
    monkeypatch.setattr(config, "LOCAL_TEST_AUTH_SECRET", "")
    auth.clear_jwks_cache()
    yield
    auth.clear_jwks_cache()


def test_valid_es256_token_passes(monkeypatch):
    priv_pem, jwk = _make_ec_keypair("ec-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [jwk])

    token = jwt.encode(_claims("owner-es"), priv_pem, algorithm="ES256", headers={"kid": "ec-1"})
    user = auth.decode_user_token(token)
    assert user["id"] == "owner-es"
    assert user["email"] == "driver@example.com"


def test_valid_rs256_token_passes(monkeypatch):
    priv_pem, _, jwk = _make_rsa_keypair("rsa-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [jwk])

    token = jwt.encode(_claims("owner-rsa"), priv_pem, algorithm="RS256", headers={"kid": "rsa-1"})
    user = auth.decode_user_token(token)
    assert user["id"] == "owner-rsa"


def test_wrong_signature_rejected(monkeypatch):
    _, pub_jwk = _make_ec_keypair("ec-1")
    attacker_priv_pem, _ = _make_ec_keypair("ec-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [pub_jwk])

    forged = jwt.encode(_claims("victim"), attacker_priv_pem, algorithm="ES256", headers={"kid": "ec-1"})
    with pytest.raises(HTTPException) as exc:
        auth.decode_user_token(forged)
    assert exc.value.status_code == 401


def test_tampered_payload_rejected(monkeypatch):
    priv_pem, jwk = _make_ec_keypair("ec-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [jwk])

    token = jwt.encode(_claims("user-1"), priv_pem, algorithm="ES256", headers={"kid": "ec-1"})
    hdr, _, sig = token.split(".")
    evil_payload = _b64u_bytes(json.dumps(_claims("admin-hacked")).encode("utf-8"))
    with pytest.raises(HTTPException) as exc:
        auth.decode_user_token(f"{hdr}.{evil_payload}.{sig}")
    assert exc.value.status_code == 401


def test_expired_and_wrong_issuer_rejected(monkeypatch):
    priv_pem, jwk = _make_ec_keypair("ec-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [jwk])

    expired = jwt.encode(
        _claims("user-1", exp_offset=-120),
        priv_pem,
        algorithm="ES256",
        headers={"kid": "ec-1"},
    )
    with pytest.raises(HTTPException) as exc:
        auth.decode_user_token(expired)
    assert exc.value.status_code == 401

    wrong_iss = jwt.encode(
        _claims("user-1", iss="https://other-project.supabase.co/auth/v1"),
        priv_pem,
        algorithm="ES256",
        headers={"kid": "ec-1"},
    )
    with pytest.raises(HTTPException) as exc2:
        auth.decode_user_token(wrong_iss)
    assert exc2.value.status_code == 401


def test_alg_none_and_hs256_confusion_rejected(monkeypatch):
    _, pub_pem, rsa_jwk = _make_rsa_keypair("rsa-1")
    monkeypatch.setattr(auth, "_fetch_jwks", lambda url: [rsa_jwk])

    none_hdr = _b64u_bytes(json.dumps({"alg": "none", "typ": "JWT"}).encode("utf-8"))
    payload = _b64u_bytes(json.dumps(_claims("hacker")).encode("utf-8"))
    with pytest.raises(HTTPException) as exc:
        auth.decode_user_token(f"{none_hdr}.{payload}.")
    assert exc.value.status_code == 401

    hs_hdr = _b64u_bytes(json.dumps({"alg": "HS256", "typ": "JWT", "kid": "rsa-1"}).encode("utf-8"))
    signing_input = f"{hs_hdr}.{payload}".encode("ascii")
    hs_sig = _b64u_bytes(hmac.new(pub_pem, signing_input, hashlib.sha256).digest())
    hs_token = f"{hs_hdr}.{payload}.{hs_sig}"
    with pytest.raises(HTTPException) as exc2:
        auth.decode_user_token(hs_token)
    assert exc2.value.status_code == 401


def test_key_rotation_refreshes_jwks_once(monkeypatch):
    priv1, jwk1 = _make_ec_keypair("old-kid")
    priv2, jwk2 = _make_ec_keypair("new-kid")
    state = {"keys": [jwk1], "calls": 0}

    def fake_fetch(url):
        assert url == f"{TEST_SUPABASE_URL}/auth/v1/.well-known/jwks.json"
        state["calls"] += 1
        return state["keys"]

    monkeypatch.setattr(auth, "_fetch_jwks", fake_fetch)
    monkeypatch.setattr(auth, "_UNKNOWN_KID_REFRESH_COOLDOWN_SEC", 0.0)

    t1 = jwt.encode(_claims("u1"), priv1, algorithm="ES256", headers={"kid": "old-kid"})
    assert auth.decode_user_token(t1)["id"] == "u1"
    assert state["calls"] == 1

    # Rotate key on Supabase
    state["keys"] = [jwk2]
    t2 = jwt.encode(_claims("u2"), priv2, algorithm="ES256", headers={"kid": "new-kid"})
    assert auth.decode_user_token(t2)["id"] == "u2"
    assert state["calls"] == 2


def test_jwks_unreachable_fails_closed_503(monkeypatch):
    priv_pem, _ = _make_ec_keypair("ec-1")

    def boom(url):
        raise HTTPException(status_code=503, detail="Unable to fetch Supabase signing keys to verify token.")

    monkeypatch.setattr(auth, "_fetch_jwks", boom)
    token = jwt.encode(_claims("u1"), priv_pem, algorithm="ES256", headers={"kid": "ec-1"})
    with pytest.raises(HTTPException) as exc:
        auth.decode_user_token(token)
    assert exc.value.status_code == 503
