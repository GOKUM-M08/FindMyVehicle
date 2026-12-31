"""Security regression tests for Phase 2 RLS fixes and backend invite/ownership guards.

IMPORTANT HONESTY NOTE:
  These tests do NOT execute real PostgreSQL / Supabase Row Level Security (RLS).
  They verify:
    1. The SQL migration files (`20261229_001_phase2_safety.sql` and
       `20261229_005_security.sql`) contain the exact hardened RLS policies
       and column-level INSERT/UPDATE grant/revoke rules.
    2. The FastAPI backend (which uses service_role and bypasses RLS) enforces
       strict vehicle ownership, verified-email matching, pending-only invite
       transitions, forced 'open' support tickets, and webhook-only auth on
       engine /reply.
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
TEST_REPLY_SECRET = "test-reply-secret-security-fixes"
os.environ["ALLOW_LOCAL_TEST_STORE"] = "true"
os.environ["LOCAL_TEST_AUTH_SECRET"] = TEST_JWT_SECRET
os.environ["SUPABASE_URL"] = ""
os.environ["SUPABASE_SERVICE_ROLE_KEY"] = ""
os.environ["TRACCAR_FORWARD_SECRET"] = TEST_FORWARD_SECRET
os.environ["TRACKER_REPLY_SECRET"] = TEST_REPLY_SECRET

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BACKEND_DIR = os.path.join(ROOT_DIR, "backend")
MIGRATION_PATH = os.path.join(ROOT_DIR, "database", "migrations", "20261229_001_phase2_safety.sql")
SECURITY_MIGRATION_PATH = os.path.join(ROOT_DIR, "database", "migrations", "20261229_005_security.sql")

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
    monkeypatch.setattr(config, "TRACKER_REPLY_SECRET", TEST_REPLY_SECRET)
    monkeypatch.setenv("ENGINE_CUTOFF_ENABLED", "false")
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


def test_security_migration_005_sql_rules():
    """Static check of 20261229_005_security.sql (does NOT run real Postgres RLS)."""
    with open(SECURITY_MIGRATION_PATH, "r", encoding="utf-8") as fh:
        sql = fh.read().lower()

    # 1. vehicles: block direct INSERT & UPDATE of imei and owner_id for anon & authenticated
    m_v_ins = re.search(r'create policy "vehicles_owner_insert"(.*?);', sql, re.S)
    assert m_v_ins is not None
    assert "auth.uid() = owner_id" in m_v_ins.group(1)
    assert "imei is null" in m_v_ins.group(1)

    m_v_upd = re.search(r'create policy "vehicles_owner_update"(.*?);', sql, re.S)
    assert m_v_upd is not None
    assert "using (auth.uid() = owner_id)" in m_v_upd.group(1)
    assert "with check (auth.uid() = owner_id)" in m_v_upd.group(1)

    assert "revoke all on public.vehicles from anon;" in sql
    assert "revoke insert, update, delete on public.vehicles from authenticated;" in sql
    v_ins_grant = re.search(r"grant insert \(([^)]+)\)\s+on public\.vehicles to authenticated;", sql)
    assert v_ins_grant is not None
    assert "imei" not in [c.strip() for c in v_ins_grant.group(1).split(",")]
    v_upd_grant = re.search(r"grant update \(([^)]+)\)\s+on public\.vehicles to authenticated;", sql)
    assert v_upd_grant is not None
    v_upd_cols = [c.strip() for c in v_upd_grant.group(1).split(",")]
    assert "imei" not in v_upd_cols
    assert "owner_id" not in v_upd_cols

    # 2. profiles: only safe columns writable by authenticated
    assert "revoke all on public.profiles from anon;" in sql
    assert "revoke insert, update, delete on public.profiles from authenticated;" in sql
    p_upd_grant = re.search(r"grant update \(([^)]+)\)\s+on public\.profiles to authenticated;", sql)
    assert p_upd_grant is not None
    p_upd_cols = [c.strip() for c in p_upd_grant.group(1).split(",")]
    assert "email" not in p_upd_cols
    assert set(p_upd_cols) == {"full_name", "city", "language", "theme_mode"}
    p_ins_grant = re.search(r"grant insert \(([^)]+)\)\s+on public\.profiles to authenticated;", sql)
    assert p_ins_grant is not None
    assert "email" not in [c.strip() for c in p_ins_grant.group(1).split(",")]

    # 3. trusted_contacts: drop contacts_recipient_select_own and lock status/contact_user_id
    assert 'drop policy if exists "contacts_recipient_select_own" on public.trusted_contacts;' in sql
    assert 'create policy "contacts_recipient_select_own"' not in sql
    assert 'create policy "contacts_owner_all"' not in sql

    m_tc_ins = re.search(r'create policy "contacts_owner_insert"(.*?);', sql, re.S)
    assert m_tc_ins is not None
    tc_ins_body = m_tc_ins.group(1)
    assert "auth.uid() = owner_id" in tc_ins_body
    assert "v.owner_id = auth.uid()" in tc_ins_body
    assert "status = 'pending'" in tc_ins_body
    assert "contact_user_id is null" in tc_ins_body
    assert "responded_at is null" in tc_ins_body

    tc_ins_grant = re.search(r"grant insert \(([^)]+)\)\s+on public\.trusted_contacts to authenticated;", sql)
    assert tc_ins_grant is not None
    tc_ins_cols = [c.strip() for c in tc_ins_grant.group(1).split(",")]
    for forbidden in ("status", "contact_user_id", "responded_at"):
        assert forbidden not in tc_ins_cols

    tc_upd_grant = re.search(r"grant update \(([^)]+)\)\s+on public\.trusted_contacts to authenticated;", sql)
    assert tc_upd_grant is not None
    tc_upd_cols = [c.strip() for c in tc_upd_grant.group(1).split(",")]
    for forbidden in ("status", "contact_user_id", "responded_at", "owner_id", "vehicle_id", "contact_email"):
        assert forbidden not in tc_upd_cols

    # 4. support_tickets: vehicle ownership check + status = 'open' + no client update/delete
    m_tk_ins = re.search(r'create policy "tickets_owner_insert"(.*?);', sql, re.S)
    assert m_tk_ins is not None
    tk_body = m_tk_ins.group(1)
    assert "auth.uid() = user_id" in tk_body
    assert "status = 'open'" in tk_body
    assert "vehicle_id is null" in tk_body
    assert "v.owner_id = auth.uid()" in tk_body
    assert "revoke insert, update, delete on public.support_tickets from authenticated;" in sql
    tk_ins_grant = re.search(r"grant insert \(([^)]+)\)\s+on public\.support_tickets to authenticated;", sql)
    assert tk_ins_grant is not None
    assert "status" not in [c.strip() for c in tk_ins_grant.group(1).split(",")]


def test_support_ticket_checks_vehicle_ownership_and_forces_open(client):
    owner = _hdr("tk-owner", "tkowner@example.com")
    other = _hdr("tk-other", "tkother@example.com")
    vid = client.post("/api/vehicles/", json={"name": "My Car"}, headers=owner).json()["id"]

    # Other user cannot attach owner's vehicle_id to a ticket
    bad = client.post(
        "/api/support/tickets",
        json={"vehicle_id": vid, "subject": "Help", "message": "Trying to reference another car", "status": "resolved"},
        headers=other,
    )
    assert bad.status_code == 403

    # Owner creates ticket with spoofed status='resolved' -> forced to 'open'
    ok = client.post(
        "/api/support/tickets",
        json={"vehicle_id": vid, "subject": "Need help", "message": "How do I link my tracker?", "status": "resolved"},
        headers=owner,
    )
    assert ok.status_code == 201
    assert ok.json()["status"] == "open"


def test_engine_reply_rejects_user_token_and_requires_webhook_secret(client, monkeypatch):
    from datetime import datetime, timezone

    monkeypatch.setenv("ENGINE_CUTOFF_ENABLED", "true")
    monkeypatch.setenv("ENGINE_CUTOFF_SIMULATION", "true")

    owner = _hdr("eng-owner", "engowner@example.com")
    get_local_test_store().seed_activation_code("860000000009009", "FMV-ENG-9009")
    vid = client.post("/api/vehicles/", json={"name": "Relay Car"}, headers=owner).json()["id"]
    client.post(
        f"/api/vehicles/{vid}/link-tracker",
        json={"imei": "860000000009009", "activation_code": "FMV-ENG-9009"},
        headers=owner,
    )
    client.post(
        "/traccar-forward",
        json={
            "uniqueId": "860000000009009",
            "latitude": 13.05,
            "longitude": 80.24,
            "speed": 0,
            "ignition": False,
            "fixTime": datetime.now(timezone.utc).isoformat(),
        },
        headers={"X-Traccar-Secret": TEST_FORWARD_SECRET},
    )
    cmd = client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    )
    assert cmd.status_code == 200
    cmd_id = cmd.json()["id"]
    assert cmd.json()["status"] == "pending_reply"

    # 1. Valid owner Bearer token WITHOUT secret -> 403
    r_user = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "FORGED_OK", "succeeded": True},
        headers=owner,
    )
    assert r_user.status_code == 403

    # 2. Traccar position-forward secret is NOT accepted on engine /reply -> 403
    r_fwd = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "WRONG_SECRET", "succeeded": True},
        headers={"X-Tracker-Reply-Secret": TEST_FORWARD_SECRET},
    )
    assert r_fwd.status_code == 403

    # 3. Unconfigured TRACKER_REPLY_SECRET -> fails closed with 503
    monkeypatch.setattr(config, "TRACKER_REPLY_SECRET", "")
    r_unconf = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "OK", "succeeded": True},
        headers=owner,
    )
    assert r_unconf.status_code == 503

    # 4. Valid TRACKER_REPLY_SECRET marks pending_reply -> done
    monkeypatch.setattr(config, "TRACKER_REPLY_SECRET", TEST_REPLY_SECRET)
    r_ok = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "RELAY_OFF_OK", "succeeded": True},
        headers={"X-Tracker-Reply-Secret": TEST_REPLY_SECRET},
    )
    assert r_ok.status_code == 200
    assert r_ok.json()["status"] == "done"

    # 5. Replayed reply on already-done command -> 409
    r_replay = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "RELAY_FAIL", "succeeded": False},
        headers={"X-Tracker-Reply-Secret": TEST_REPLY_SECRET},
    )
    assert r_replay.status_code == 409


def test_create_vehicle_ignores_spoofed_imei(client):
    owner = _hdr("veh-owner", "vehowner@example.com")
    r = client.post(
        "/api/vehicles/",
        json={"name": "No Spoof Car", "imei": "860000000099999"},
        headers=owner,
    )
    assert r.status_code == 201
    assert r.json()["imei"] is None

    vid = r.json()["id"]
    p = client.patch(
        f"/api/vehicles/{vid}",
        json={"name": "Renamed Car", "imei": "860000000099999", "owner_id": "someone-else"},
        headers=owner,
    )
    assert p.status_code == 200
    assert p.json()["name"] == "Renamed Car"
    assert p.json()["imei"] is None
    assert p.json()["owner_id"] == "veh-owner"
