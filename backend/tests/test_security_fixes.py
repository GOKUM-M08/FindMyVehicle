"""Security regression tests for Phase 2 RLS fixes and backend invite/ownership guards.

IMPORTANT HONESTY NOTE:
  These tests do NOT execute real PostgreSQL / Supabase Row Level Security (RLS).
  They verify:
    1. The SQL migration file (`20261229_001_phase2_safety.sql`) contains the
       exact hardened RLS policies and column-level UPDATE grant/revoke rules.
    2. The FastAPI backend (which uses service_role and bypasses RLS) enforces
       strict vehicle ownership, verified-email matching, and pending-only
       invite response transitions.
  Real RLS enforcement should still be tested directly against a staging
  Supabase Postgres instance before launch.
"""

from __future__ import annotations

import os
import re
import sys
import time

import pytest
from fastapi.testclient import TestClient
from jose import jwt

TEST_JWT_SECRET = "test-jwt-secret-security-fixes"
TEST_FORWARD_SECRET = "test-forward-secret-security-fixes"
os.environ["ALLOW_LOCAL_TEST_STORE"] = "true"
os.environ["LOCAL_TEST_AUTH_SECRET"] = TEST_JWT_SECRET
os.environ["SUPABASE_URL"] = ""
os.environ["SUPABASE_SERVICE_ROLE_KEY"] = ""
os.environ["TRACCAR_FORWARD_SECRET"] = TEST_FORWARD_SECRET

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BACKEND_DIR = os.path.join(ROOT_DIR, "backend")
MIGRATION_PATH = os.path.join(ROOT_DIR, "database", "migrations", "20261229_001_phase2_safety.sql")

if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import auth as auth_module  # noqa: E402
import config  # noqa: E402
import store as store_module  # noqa: E402
from main import app  # noqa: E402
from rate_limit import reset_rate_limits  # noqa: E402
from store import get_local_test_store  # noqa: E402


def _hdr(user_id: str, email: str, *, email_verified: bool | None = True) -> dict[str, str]:
    claims = {
        "sub": user_id,
        "email": email,
        "role": "authenticated",
        "iat": int(time.time()),
        "exp": int(time.time()) + 3600,
    }
    if email_verified is not None:
        claims["email_verified"] = email_verified
    tok = jwt.encode(claims, TEST_JWT_SECRET, algorithm="HS256")
    return {"Authorization": f"Bearer {tok}"}


@pytest.fixture(autouse=True)
def clean_env(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", "")
    monkeypatch.setattr(config, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(store_module, "supabase", None)
    monkeypatch.setattr(auth_module, "supabase", None)
    monkeypatch.setattr(config, "ALLOW_LOCAL_TEST_STORE", True)
    monkeypatch.setattr(config, "LOCAL_TEST_AUTH_SECRET", TEST_JWT_SECRET)
    monkeypatch.setattr(config, "TRACCAR_FORWARD_SECRET", TEST_FORWARD_SECRET)
    get_local_test_store().reset()
    reset_rate_limits()
    yield


@pytest.fixture()
def client():
    return TestClient(app)


def test_phase2_migration_sql_rls_hardening():
    with open(MIGRATION_PATH, "r", encoding="utf-8") as fh:
        sql = fh.read().lower()

    # 1. contacts_owner_all checks owner_id AND vehicle ownership in USING and WITH CHECK
    m_contacts = re.search(r'create policy "contacts_owner_all"(.*?);', sql, re.S)
    assert m_contacts is not None
    block = m_contacts.group(1)
    assert "using (" in block and "with check (" in block
    using_part, check_part = block.split("with check (", 1)
    for part in (using_part, check_part):
        assert "auth.uid() = owner_id" in part
        assert "from public.vehicles v" in part
        assert "v.id = trusted_contacts.vehicle_id" in part
        assert "v.owner_id = auth.uid()" in part

    # 2. contacts_recipient_respond policy is completely removed
    assert 'create policy "contacts_recipient_respond"' not in sql

    # 3. alerts_owner_update_read uses matching ownership check in WITH CHECK, not (true)
    m_alerts = re.search(r'create policy "alerts_owner_update_read"(.*?);', sql, re.S)
    assert m_alerts is not None
    a_block = m_alerts.group(1)
    assert "with check (true)" not in a_block
    a_using, a_check = a_block.split("with check (", 1)
    for part in (a_using, a_check):
        assert "from public.vehicles v" in part
        assert "v.id = alerts.vehicle_id" in part
        assert "v.owner_id = auth.uid()" in part

    # Column-level UPDATE privileges on public.alerts
    assert "revoke update on public.alerts from anon, authenticated;" in sql
    assert "grant update (is_read) on public.alerts to authenticated;" in sql


def test_invite_contact_requires_vehicle_ownership_and_blocks_duplicates(client):
    owner = _hdr("owner-1", "owner@example.com")
    attacker = _hdr("attacker-1", "attacker@example.com")

    vid = client.post("/api/vehicles/", json={"name": "Owner Car"}, headers=owner).json()["id"]

    # Attacker cannot add trusted contacts to Owner's car
    bad = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={
            "contact_email": "attacker@example.com",
            "contact_name": "Self",
            "owner_id": "attacker-1",
            "status": "accepted",
        },
        headers=attacker,
    )
    assert bad.status_code == 403

    # Owner creates invite; spoofed owner_id/status in body are ignored
    ok = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={
            "contact_email": "Mom@Example.com",
            "contact_name": "Amma",
            "alert_types": ["theft", "tamper"],
            "status": "accepted",
        },
        headers=owner,
    )
    assert ok.status_code == 201
    assert ok.json()["status"] == "pending"
    assert ok.json()["owner_id"] == "owner-1"
    assert ok.json()["contact_email"] == "mom@example.com"

    # Duplicate active/pending invite is rejected
    dup = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={"contact_email": "mom@example.com", "alert_types": ["theft"]},
        headers=owner,
    )
    assert dup.status_code == 409


def test_respond_invite_requires_verified_matching_email_and_pending_status(client):
    owner = _hdr("owner-2", "owner2@example.com")
    vid = client.post("/api/vehicles/", json={"name": "Safe Car"}, headers=owner).json()["id"]

    inv = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={"contact_email": "sister@example.com", "alert_types": ["theft"]},
        headers=owner,
    )
    assert inv.status_code == 201
    cid = inv.json()["id"]

    # 1. Unverified matching email CANNOT view or accept pending invite
    unverified = _hdr("sis-unverified", "sister@example.com", email_verified=False)
    assert client.get("/api/contacts/invites", headers=unverified).json()["invites"] == []
    r1 = client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=unverified)
    assert r1.status_code == 403

    # 2. Missing email_verified claim defaults to unverified -> rejected
    missing_flag = _hdr("sis-missing", "sister@example.com", email_verified=None)
    r2 = client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=missing_flag)
    assert r2.status_code == 403

    # 3. Verified DIFFERENT email -> rejected
    other_verified = _hdr("other-v", "someoneelse@example.com", email_verified=True)
    r3 = client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=other_verified)
    assert r3.status_code == 403

    # 4. Verified MATCHING email while pending -> accepted
    sister = _hdr("sis-verified", "Sister@Example.com", email_verified=True)
    assert len(client.get("/api/contacts/invites", headers=sister).json()["invites"]) == 1
    r4 = client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=sister)
    assert r4.status_code == 200
    assert r4.json()["status"] == "accepted"

    # 5. Trying to change after already accepted -> 409 (no longer pending)
    r5 = client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "decline"}, headers=sister)
    assert r5.status_code == 409

    # 6. Declined invite cannot later be accepted -> 409
    inv2 = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={"contact_email": "dad@example.com", "alert_types": ["theft"]},
        headers=owner,
    )
    cid2 = inv2.json()["id"]
    dad = _hdr("dad-v", "dad@example.com", email_verified=True)
    assert client.post(f"/api/contacts/invites/{cid2}/respond", json={"decision": "decline"}, headers=dad).status_code == 200
    assert client.post(f"/api/contacts/invites/{cid2}/respond", json={"decision": "accept"}, headers=dad).status_code == 409

    # 7. Revoked invite cannot be accepted -> 409
    inv3 = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={"contact_email": "bro@example.com", "alert_types": ["theft"]},
        headers=owner,
    )
    cid3 = inv3.json()["id"]
    get_local_test_store().update_trusted_contact(cid3, {"status": "revoked"})
    bro = _hdr("bro-v", "bro@example.com", email_verified=True)
    assert client.post(f"/api/contacts/invites/{cid3}/respond", json={"decision": "accept"}, headers=bro).status_code == 409
