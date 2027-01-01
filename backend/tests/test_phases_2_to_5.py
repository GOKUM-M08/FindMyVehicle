"""Comprehensive automated backend tests for Phases 2, 3, 4, and 5."""

from __future__ import annotations

import os
import sys
import time
from datetime import date, datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient
from jose import jwt

TEST_JWT_SECRET = "test-jwt-secret-phases-2-5"
TEST_FORWARD_SECRET = "test-forward-secret-phases-2-5"
TEST_REPLY_SECRET = "test-reply-secret-phases-2-5"
os.environ["ALLOW_LOCAL_TEST_STORE"] = "true"
os.environ["LOCAL_TEST_AUTH_SECRET"] = TEST_JWT_SECRET
os.environ["SUPABASE_URL"] = ""
os.environ["SUPABASE_SERVICE_ROLE_KEY"] = ""
os.environ["TRACCAR_FORWARD_SECRET"] = TEST_FORWARD_SECRET
os.environ["TRACKER_REPLY_SECRET"] = TEST_REPLY_SECRET

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import auth as auth_module  # noqa: E402
import config  # noqa: E402
import store as store_module  # noqa: E402
from logging_utils import mask_imei, redact_text  # noqa: E402
from main import app  # noqa: E402
from rate_limit import reset_rate_limits  # noqa: E402
from store import get_local_test_store  # noqa: E402


def _hdr(user_id: str, email: str, email_verified: bool = True) -> dict[str, str]:
    now = int(time.time())
    tok = jwt.encode(
        {
            "sub": user_id,
            "email": email,
            "email_verified": email_verified,
            "role": "authenticated",
            "iat": now,
            "exp": now + 3600,
        },
        TEST_JWT_SECRET,
        algorithm="HS256",
    )
    return {"Authorization": f"Bearer {tok}"}


def _fwd_hdr() -> dict[str, str]:
    return {"X-Traccar-Secret": TEST_FORWARD_SECRET}


@pytest.fixture(autouse=True)
def clean_env(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", "")
    monkeypatch.setattr(config, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(auth_module, "supabase", None)
    monkeypatch.setattr(store_module, "supabase", None)
    monkeypatch.setattr(config, "ALLOW_LOCAL_TEST_STORE", True)
    monkeypatch.setattr(config, "LOCAL_TEST_AUTH_SECRET", TEST_JWT_SECRET)
    monkeypatch.setattr(config, "TRACCAR_FORWARD_SECRET", TEST_FORWARD_SECRET)
    monkeypatch.setattr(config, "TRACKER_REPLY_SECRET", TEST_REPLY_SECRET)
    monkeypatch.setenv("ENGINE_CUTOFF_ENABLED", "false")
    monkeypatch.setenv("ENGINE_CUTOFF_SIMULATION", "false")
    get_local_test_store().reset()
    reset_rate_limits()
    yield


@pytest.fixture()
def client():
    return TestClient(app)


def _create_and_link(client, user_h, imei="860000000001001", city="Chennai"):
    get_local_test_store().seed_activation_code(imei, "FMV-CODE-1111")
    vid = client.post(
        "/api/vehicles/",
        json={"name": "Owner Car", "city": city, "fuel_type": "petrol", "mileage_kmpl": 15.0},
        headers=user_h,
    ).json()["id"]
    r = client.post(
        f"/api/vehicles/{vid}/link-tracker",
        json={"imei": imei, "activation_code": "FMV-CODE-1111"},
        headers=user_h,
    )
    assert r.status_code == 200
    return vid


def test_phase2_geofence_theft_tamper_overspeed_and_strict_contact_privacy(client):
    owner = _hdr("owner-p2", "owner@example.com")
    family = _hdr("family-p2", "mom@example.com")
    stranger = _hdr("stranger-p2", "stranger@example.com")
    vid = _create_and_link(client, owner)

    # Create geofence (Home zone, 300m radius)
    gf = client.post(
        f"/api/vehicles/{vid}/geofences",
        json={"name": "Home", "center_lat": 13.0418, "center_lon": 80.2341, "radius_m": 300},
        headers=owner,
    )
    assert gf.status_code == 201

    # Invite trusted contact (pending -> cannot see alerts yet)
    inv = client.post(
        f"/api/vehicles/{vid}/contacts",
        json={"contact_email": "mom@example.com", "contact_name": "Amma", "alert_types": ["theft", "geofence_exit", "tamper"]},
        headers=owner,
    )
    assert inv.status_code == 201
    cid = inv.json()["id"]
    assert client.get("/api/contacts/alerts", headers=family).json()["alerts"] == []

    # Stranger cannot respond to mom's invite
    assert client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=stranger).status_code == 403

    # Mom accepts invite
    assert client.post(f"/api/contacts/invites/{cid}/respond", json={"decision": "accept"}, headers=family).status_code == 200

    # Strict privacy: EVEN AFTER accepting, family CANNOT see live tracking, trips, history, or vehicle record!
    assert client.get(f"/api/vehicles/{vid}", headers=family).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/live", headers=family).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/history", headers=family).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/trips", headers=family).status_code == 403

    # Enable driving alerts too for harsh braking check
    client.put(
        f"/api/vehicles/{vid}/alert-preferences",
        json={"overspeed_limit_kmh": 60, "driving_alerts_enabled": True},
        headers=owner,
    )

    now = datetime.now(timezone.utc)
    # Fix 1: Parked inside Home
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000001001", "latitude": 13.0418, "longitude": 80.2341, "speed": 0, "ignition": False, "charge": True, "fixTime": (now - timedelta(seconds=10)).isoformat()},
        headers=_fwd_hdr(),
    )
    # Fix 2: Leaves Home while ignition OFF, overspeeds (85 km/h), power cut (charge=False)
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000001001", "latitude": 13.0500, "longitude": 80.2400, "speed": 85, "ignition": False, "charge": False, "fixTime": (now - timedelta(seconds=5)).isoformat()},
        headers=_fwd_hdr(),
    )
    # Fix 3: Sudden speed drop (85 -> 10 in 5s = -15 km/h/s) -> harsh braking estimate
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000001001", "latitude": 13.0510, "longitude": 80.2410, "speed": 10, "ignition": True, "charge": True, "fixTime": now.isoformat()},
        headers=_fwd_hdr(),
    )

    owner_alerts = client.get(f"/api/vehicles/{vid}/alerts", headers=owner).json()
    owner_types = {a["type"] for a in owner_alerts["alerts"]}
    assert {"geofence_exit", "theft", "tamper", "overspeed", "harsh_braking"}.issubset(owner_types)

    # Family sees ONLY allowed alert types with snapshot lat/lon (no overspeed or harsh_braking)
    shared = client.get("/api/contacts/alerts", headers=family).json()["alerts"]
    shared_types = {a["type"] for a in shared}
    assert shared_types == {"geofence_exit", "theft", "tamper"}
    assert "lat" in shared[0]["snapshot"] and "lon" in shared[0]["snapshot"]

    # Mark all read
    assert client.post(f"/api/vehicles/{vid}/alerts/read-all", headers=owner).json()["marked_read"] >= 5


def test_phase3_fuel_price_fallback_estimate_logs_docs_maintenance(client):
    owner = _hdr("owner-p3", "o3@example.com")
    other = _hdr("other-p3", "other3@example.com")
    vid = _create_and_link(client, owner, imei="860000000002002", city="Chennai")

    # Before any daily price saved -> honestly unavailable
    fp = client.get(f"/api/vehicles/{vid}/fuel-price", headers=owner).json()
    assert fp["available"] is False
    assert fp["petrol_price"] is None

    # Save yesterday's price to prove fallback returns last price + date + is_stale=True
    yesterday = (date.today() - timedelta(days=1)).isoformat()
    get_local_test_store().save_fuel_price(
        {"city": "Chennai", "petrol_price": 102.0, "diesel_price": 94.0, "price_date": yesterday, "provider": "test"}
    )
    fp2 = client.get(f"/api/vehicles/{vid}/fuel-price", headers=owner).json()
    assert fp2["available"] is True
    assert fp2["petrol_price"] == 102.0
    assert fp2["price_date"] == yesterday
    assert fp2["is_stale"] is True

    # Log actual fill-up
    log = client.post(
        f"/api/vehicles/{vid}/fuel-logs",
        json={"fuel_type": "petrol", "litres": 20.0, "price_per_litre": 102.0, "full_tank": True},
        headers=owner,
    )
    assert log.status_code == 201
    assert log.json()["total_cost"] == 2040.0
    assert client.get(f"/api/vehicles/{vid}/fuel-logs", headers=other).status_code == 403

    # Documents: expired + due soon + valid
    exp_soon = (date.today() + timedelta(days=10)).isoformat()
    doc = client.post(
        f"/api/vehicles/{vid}/documents",
        json={"doc_type": "insurance", "expiry_date": exp_soon, "remind_days_before": 30},
        headers=owner,
    )
    assert doc.status_code == 201
    assert doc.json()["status"] == "due_soon"

    # Maintenance reminder create + mark done
    rem = client.post(
        f"/api/vehicles/{vid}/maintenance",
        json={"category": "oil", "title": "Engine oil change", "due_date": exp_soon},
        headers=owner,
    )
    assert rem.status_code == 201
    rid = rem.json()["id"]
    upd = client.patch(f"/api/vehicles/{vid}/maintenance/{rid}", json={"is_done": True}, headers=owner)
    assert upd.json()["is_done"] is True

    # Fuel estimate clearly labelled Estimate
    est = client.get(f"/api/vehicles/{vid}/fuel-estimate", headers=owner).json()
    assert est["label"] == "Estimate"
    assert est["available"] is True


def test_phase4_assistant_risk_diagnostics_support_export_delete(client):
    owner = _hdr("owner-p4", "o4@example.com")
    vid = _create_and_link(client, owner, imei="860000000003003")

    summary = client.get(f"/api/vehicles/{vid}/assistant-summary", headers=owner).json()
    assert summary["vehicle_name"] == "Owner Car"

    risk = client.get(f"/api/vehicles/{vid}/driving-risk", headers=owner).json()
    assert risk["level"] == "low"
    assert "does not predict accidents" in risk["disclaimer_en"]

    diag = client.get(f"/api/vehicles/{vid}/diagnostics", headers=owner).json()
    assert diag["available"] is False
    assert "Not available" in diag["note"]

    faqs = client.get("/api/support/faq").json()["faqs"]
    assert len(faqs) >= 3
    ticket = client.post(
        "/api/support/tickets",
        json={"vehicle_id": vid, "subject": "App question", "message": "How do I link my second car?"},
        headers=owner,
    )
    assert ticket.status_code == 201
    assert len(client.get("/api/support/tickets", headers=owner).json()["tickets"]) == 1

    export_data = client.get("/api/account/export", headers=owner).json()
    assert export_data["user_id"] == "owner-p4"
    assert len(export_data["vehicles"]) == 1

    # Delete account requires exact DELETE
    assert client.request("DELETE", "/api/account", json={"confirm_text": "nope"}, headers=owner).status_code == 400
    assert client.request("DELETE", "/api/account", json={"confirm_text": "DELETE"}, headers=owner).status_code == 200
    assert client.get("/api/vehicles/", headers=owner).json()["vehicles"] == []


def test_phase5_engine_safety_interlocks(client, monkeypatch):
    owner = _hdr("owner-p5", "o5@example.com")
    other = _hdr("other-p5", "other5@example.com")
    vid = _create_and_link(client, owner, imei="860000000004004")

    # 1. Disabled by default -> refused (409)
    assert client.get(f"/api/vehicles/{vid}/engine/status", headers=owner).json()["enabled"] is False
    r_disabled = client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    )
    assert r_disabled.status_code == 409

    # Enable in simulation mode for interlock testing
    monkeypatch.setenv("ENGINE_CUTOFF_ENABLED", "true")
    monkeypatch.setenv("ENGINE_CUTOFF_SIMULATION", "true")

    # 2. Other user cannot control owner's car
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=other,
    ).status_code == 403

    # 3. No live reading -> refused & never queued
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    ).status_code == 409

    # 4. Moving car -> refused
    now = datetime.now(timezone.utc)
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000004004", "latitude": 13.04, "longitude": 80.23, "speed": 25, "ignition": True, "fixTime": now.isoformat()},
        headers=_fwd_hdr(),
    )
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    ).status_code == 409

    # 5. Speed 0 but ignition ON -> refused
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000004004", "latitude": 13.04, "longitude": 80.23, "speed": 0, "ignition": True, "fixTime": now.isoformat()},
        headers=_fwd_hdr(),
    )
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    ).status_code == 409

    # 6. Stale reading -> refused
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000004004", "latitude": 13.04, "longitude": 80.23, "speed": 0, "ignition": False, "fixTime": (now - timedelta(minutes=5)).isoformat()},
        headers=_fwd_hdr(),
    )
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    ).status_code == 409

    # 6b. Rate limiter enforces max 5 engine requests/min
    assert client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    ).status_code == 429

    # Reset rate-limit window to test valid stationary cut-off flow
    reset_rate_limits()

    # 7. Fresh + speed 0 + ignition OFF + confirmed + password reverified -> pending_reply (NOT done yet!)
    client.post(
        "/traccar-forward",
        json={"uniqueId": "860000000004004", "latitude": 13.04, "longitude": 80.23, "speed": 0, "ignition": False, "fixTime": now.isoformat()},
        headers=_fwd_hdr(),
    )
    ok = client.post(
        f"/api/vehicles/{vid}/engine/cutoff",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    )
    assert ok.status_code == 200
    assert ok.json()["status"] == "pending_reply"
    cmd_id = ok.json()["id"]

    # Normal user Bearer token CANNOT forge a tracker reply
    forged = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "RELAY_OFF_OK", "succeeded": True},
        headers=owner,
    )
    assert forged.status_code == 403

    # Becomes "done" ONLY after authenticated tracker webhook replies
    replied = client.post(
        f"/api/vehicles/{vid}/engine/commands/{cmd_id}/reply",
        json={"reply_text": "RELAY_OFF_OK", "succeeded": True},
        headers={"X-Tracker-Reply-Secret": TEST_REPLY_SECRET},
    )
    assert replied.status_code == 200
    assert replied.json()["status"] == "done"
    assert replied.json()["tracker_reply"] == "RELAY_OFF_OK"

    # Safe restore works too
    restored = client.post(
        f"/api/vehicles/{vid}/engine/restore",
        json={"confirmed": True, "password_reverified": True},
        headers=owner,
    )
    assert restored.status_code == 200
    assert restored.json()["action"] == "restore"


def test_pii_redaction_helper():
    raw = "Bearer abc.def.ghi email=owner@example.com imei=860000000004004"
    redacted = redact_text(raw)
    assert "abc.def.ghi" not in redacted
    assert "owner@example.com" not in redacted
    assert "860000000004004" not in redacted
    assert mask_imei("860000000004004") == "8600****4004"


def test_geofence_radius_max_20km(client):
    owner = _hdr("gf-owner", "gfowner@example.com")
    vid = _create_and_link(client, owner, imei="860000000008080")

    # 20,000 m (20 km) and 50 m succeed
    ok_max = client.post(
        f"/api/vehicles/{vid}/geofences",
        json={"name": "City", "center_lat": 13.08, "center_lon": 80.27, "radius_m": 20000},
        headers=owner,
    )
    assert ok_max.status_code == 201
    gid = ok_max.json()["id"]

    ok_min = client.post(
        f"/api/vehicles/{vid}/geofences",
        json={"name": "Gate", "center_lat": 13.08, "center_lon": 80.27, "radius_m": 50},
        headers=owner,
    )
    assert ok_min.status_code == 201

    # > 20,000 m and < 50 m rejected on BOTH create and update
    assert client.post(
        f"/api/vehicles/{vid}/geofences",
        json={"name": "TooBig", "center_lat": 13.08, "center_lon": 80.27, "radius_m": 20001},
        headers=owner,
    ).status_code == 422
    assert client.post(
        f"/api/vehicles/{vid}/geofences",
        json={"name": "TooSmall", "center_lat": 13.08, "center_lon": 80.27, "radius_m": 49},
        headers=owner,
    ).status_code == 422
    assert client.patch(
        f"/api/vehicles/{vid}/geofences/{gid}",
        json={"radius_m": 20001},
        headers=owner,
    ).status_code == 422
    assert client.patch(
        f"/api/vehicles/{vid}/geofences/{gid}",
        json={"radius_m": 15000},
        headers=owner,
    ).status_code == 200
