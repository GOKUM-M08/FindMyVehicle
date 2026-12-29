"""Automated Phase 1 backend tests.

Covers:
- Auth required (401 without or with invalid token)
- Vehicle CRUD & multi-car support
- GPS tracker linking with one-time activation code & IMEI uniqueness
- Strict cross-user isolation (User B cannot view, edit, delete, or track User A's car)
- Traccar forward secret validation, knots -> km/h conversion, unknown IMEI ignored
- Freshness check (stale timestamp > 60s returns offline & speed=None)
- Real trip detection (distance, duration, avg/max speed, route points)
"""

from __future__ import annotations

import os
import sys
import time
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient
from jose import jwt

# Configure local test store before importing app modules.
TEST_JWT_SECRET = "test-jwt-secret-only-for-pytest"
TEST_FORWARD_SECRET = "test-forward-secret-only-for-pytest"
os.environ["ALLOW_LOCAL_TEST_STORE"] = "true"
os.environ["LOCAL_TEST_AUTH_SECRET"] = TEST_JWT_SECRET
os.environ["SUPABASE_URL"] = ""
os.environ["SUPABASE_SERVICE_ROLE_KEY"] = ""
os.environ["TRACCAR_FORWARD_SECRET"] = TEST_FORWARD_SECRET

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import config  # noqa: E402
import store as store_module  # noqa: E402
from main import app  # noqa: E402
from store import get_local_test_store  # noqa: E402


def _make_token(user_id: str, email: str) -> str:
    now = int(time.time())
    return jwt.encode(
        {"sub": user_id, "email": email, "role": "authenticated", "iat": now, "exp": now + 3600},
        TEST_JWT_SECRET,
        algorithm="HS256",
    )


@pytest.fixture(autouse=True)
def reset_state(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", "")
    monkeypatch.setattr(config, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(store_module, "supabase", None)
    monkeypatch.setattr(config, "ALLOW_LOCAL_TEST_STORE", True)
    monkeypatch.setattr(config, "LOCAL_TEST_AUTH_SECRET", TEST_JWT_SECRET)
    monkeypatch.setattr(config, "TRACCAR_FORWARD_SECRET", TEST_FORWARD_SECRET)
    get_local_test_store().reset()
    yield


@pytest.fixture()
def client():
    return TestClient(app)


def test_health_and_auth_required(client):
    assert client.get("/health").status_code == 200
    assert client.get("/api/vehicles/").status_code == 401
    bad = client.get("/api/vehicles/", headers={"Authorization": "Bearer not-a-valid-jwt"})
    assert bad.status_code == 401


def test_vehicle_crud_and_tracker_linking_rules(client):
    store = get_local_test_store()
    imei = "860000000000101"
    store.seed_activation_code(imei, "FMV-ABCD-1234")

    user_a = {"Authorization": f"Bearer {_make_token('user-a', 'a@example.com')}"}
    user_b = {"Authorization": f"Bearer {_make_token('user-b', 'b@example.com')}"}

    # Create vehicle for User A
    res = client.post(
        "/api/vehicles/",
        json={"name": "City Sedan", "reg_number": "TN01AB1234", "fuel_type": "petrol", "mileage_kmpl": 16.5, "city": "Chennai"},
        headers=user_a,
    )
    assert res.status_code == 201
    vid_a = res.json()["id"]

    # Wrong activation code rejected
    bad_code = client.post(
        f"/api/vehicles/{vid_a}/link-tracker",
        json={"imei": imei, "activation_code": "FMV-WRONG-0000"},
        headers=user_a,
    )
    assert bad_code.status_code == 403

    # Correct activation code succeeds
    linked = client.post(
        f"/api/vehicles/{vid_a}/link-tracker",
        json={"imei": imei, "activation_code": "fmv-abcd-1234"},
        headers=user_a,
    )
    assert linked.status_code == 200
    assert linked.json()["status"] == "linked"
    assert linked.json()["vehicle"]["imei"] == imei

    # User B cannot claim same IMEI on their own car
    res_b = client.post("/api/vehicles/", json={"name": "Other Car"}, headers=user_b)
    vid_b = res_b.json()["id"]
    dup = client.post(
        f"/api/vehicles/{vid_b}/link-tracker",
        json={"imei": imei, "activation_code": "FMV-ABCD-1234"},
        headers=user_b,
    )
    assert dup.status_code == 409


def test_cross_user_isolation(client):
    store = get_local_test_store()
    store.seed_activation_code("860000000000202", "FMV-1111-2222")

    user_a = {"Authorization": f"Bearer {_make_token('owner-1', 'owner1@example.com')}"}
    user_b = {"Authorization": f"Bearer {_make_token('attacker-2', 'other@example.com')}"}

    vid = client.post("/api/vehicles/", json={"name": "Owner Car"}, headers=user_a).json()["id"]
    client.post(
        f"/api/vehicles/{vid}/link-tracker",
        json={"imei": "860000000000202", "activation_code": "FMV-1111-2222"},
        headers=user_a,
    )

    # User B sees empty list and gets 403 on EVERY Owner A route
    assert client.get("/api/vehicles/", headers=user_b).json()["vehicles"] == []
    assert client.get(f"/api/vehicles/{vid}", headers=user_b).status_code == 403
    assert client.patch(f"/api/vehicles/{vid}", json={"name": "Hacked"}, headers=user_b).status_code == 403
    assert client.delete(f"/api/vehicles/{vid}", headers=user_b).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/live", headers=user_b).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/summary", headers=user_b).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/history", headers=user_b).status_code == 403
    assert client.get(f"/api/vehicles/{vid}/trips", headers=user_b).status_code == 403


def test_traccar_forward_secret_knots_and_unknown_imei(client):
    store = get_local_test_store()
    imei = "860000000000303"
    store.seed_activation_code(imei, "FMV-3333-4444")
    user = {"Authorization": f"Bearer {_make_token('u3', 'u3@example.com')}"}
    vid = client.post("/api/vehicles/", json={"name": "My Hatchback"}, headers=user).json()["id"]
    client.post(f"/api/vehicles/{vid}/link-tracker", json={"imei": imei, "activation_code": "FMV-3333-4444"}, headers=user)

    # Missing or bad secret rejected
    assert client.get(f"/traccar-forward?uniqueId={imei}&latitude=13.04&longitude=80.23&speed=10").status_code == 403

    # Unknown IMEI ignored safely (does not break bus or car backends)
    ign = client.get(
        "/traccar-forward?uniqueId=999999999999999&latitude=13.04&longitude=80.23&speed=10",
        headers={"X-Traccar-Secret": TEST_FORWARD_SECRET},
    )
    assert ign.status_code == 200
    assert ign.json()["status"] == "ignored"

    # GET converts 20 knots -> ~37.04 km/h
    ok = client.get(
        f"/traccar-forward?uniqueId={imei}&latitude=13.04&longitude=80.23&speed=20&ignition=true",
        headers={"X-Traccar-Secret": TEST_FORWARD_SECRET},
    )
    assert ok.status_code == 200
    assert ok.json()["speed_kmh"] == pytest.approx(37.04, rel=1e-2)
    assert ok.json()["movement_status"] == "moving"

    live = client.get(f"/api/vehicles/{vid}/live", headers=user).json()
    assert live["is_live"] is True
    assert live["status"] == "moving"
    assert live["speed_kmh"] == pytest.approx(37.04, rel=1e-2)
    assert live["fuel_pct"] is None  # Never fake fuel level


def test_stale_timestamp_marked_offline_and_trip_recorded(client):
    store = get_local_test_store()
    imei = "860000000000404"
    store.seed_activation_code(imei, "FMV-5555-6666")
    user = {"Authorization": f"Bearer {_make_token('u4', 'u4@example.com')}"}
    vid = client.post("/api/vehicles/", json={"name": "Trip SUV"}, headers=user).json()["id"]
    client.post(f"/api/vehicles/{vid}/link-tracker", json={"imei": imei, "activation_code": "FMV-5555-6666"}, headers=user)

    headers = {"X-Traccar-Secret": TEST_FORWARD_SECRET}
    base = datetime.now(timezone.utc) - timedelta(minutes=10)
    points = [
        (13.0418, 80.2341, 30.0, True, 0),
        (13.0442, 80.2428, 36.0, True, 90),
        (13.0407, 80.2484, 28.0, True, 180),
        (13.0378, 80.2496, 0.0, False, 240),
    ]
    for lat, lon, spd, ign, offset_s in points:
        resp = client.post(
            "/traccar-forward",
            json={
                "uniqueId": imei,
                "latitude": lat,
                "longitude": lon,
                "speed": spd,
                "ignition": ign,
                "fixTime": (base + timedelta(seconds=offset_s)).isoformat(),
            },
            headers=headers,
        )
        assert resp.status_code == 200

    # Last point is ~6 minutes old -> must report OFFLINE, not live!
    live = client.get(f"/api/vehicles/{vid}/live", headers=user).json()
    assert live["is_live"] is False
    assert live["status"] == "offline"
    assert live["speed_kmh"] is None

    # Trip should be completed with positive distance & duration
    trips = client.get(f"/api/vehicles/{vid}/trips", headers=user).json()["trips"]
    assert len(trips) == 1
    trip = trips[0]
    assert trip["is_active"] is False
    assert trip["distance_km"] > 1.0
    assert trip["duration_sec"] == 240
    assert trip["max_speed_kmh"] == 36.0

    # Route points match the trip
    detail = client.get(f"/api/vehicles/{vid}/trips/{trip['id']}", headers=user).json()
    assert len(detail["points"]) == 4
