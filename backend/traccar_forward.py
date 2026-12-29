"""Authenticated Traccar position receiver for Find My Vehicle.

Reuses the reliable GET query-string forwarding pattern from Find My Bus,
with shared-secret verification, optional extra fields (only stored when the
GPS tracker sends them), and automatic trip detection.
"""

from __future__ import annotations

import hmac
from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Header, HTTPException, Query, Request

import config
from services.broadcast import broadcast_vehicle_position, cache_vehicle_position
from services.safety import evaluate_safety_events
from services.trips import compute_movement_status, parse_utc_iso, process_trip_point
from store import get_store

router = APIRouter()


def _verify_forward_secret(header_secret: Optional[str], query_secret: Optional[str]) -> None:
    expected = config.TRACCAR_FORWARD_SECRET
    if not expected:
        raise HTTPException(
            status_code=500,
            detail="TRACCAR_FORWARD_SECRET is not configured on the server.",
        )
    provided = (header_secret or query_secret or "").strip()
    if not provided or not hmac.compare_digest(provided, expected):
        raise HTTPException(status_code=403, detail="Invalid forwarding secret.")


def _parse_optional_bool(raw: Optional[object]) -> Optional[bool]:
    if raw is None or raw == "":
        return None
    if isinstance(raw, bool):
        return raw
    text = str(raw).strip().lower()
    if text in ("true", "1", "yes", "on"):
        return True
    if text in ("false", "0", "no", "off"):
        return False
    return None


def _parse_optional_float(raw: Optional[object]) -> Optional[float]:
    if raw is None or raw == "":
        return None
    try:
        return float(raw)
    except (TypeError, ValueError):
        return None


async def handle_position(
    unique_id: Optional[str],
    latitude: Optional[float],
    longitude: Optional[float],
    speed_raw: Optional[float],
    speed_unit: str = "knots",
    fix_time: Optional[str] = None,
    course: Optional[float] = None,
    ignition: Optional[bool] = None,
    ext_power: Optional[bool] = None,
    battery_v: Optional[float] = None,
    fuel_pct: Optional[float] = None,
) -> dict:
    if not unique_id or latitude is None or longitude is None:
        return {"status": "ignored", "reason": "missing_required_fields"}

    store = get_store()
    vehicle = store.get_vehicle_by_imei(str(unique_id).strip())
    if not vehicle:
        return {"status": "ignored", "reason": "unknown_imei"}

    speed_val = _parse_optional_float(speed_raw)
    if speed_val is None:
        speed_kmh = 0.0
    else:
        speed_kmh = round(speed_val * 1.852, 2) if speed_unit == "knots" else round(speed_val, 2)

    parsed_fix = parse_utc_iso(fix_time) or datetime.now(timezone.utc)
    fix_iso = parsed_fix.isoformat()
    status = compute_movement_status(speed_kmh, ignition, fix_iso)

    state = {
        "latitude": float(latitude),
        "longitude": float(longitude),
        "speed_kmh": speed_kmh,
        "course": course,
        "ignition": ignition,
        "ext_power": ext_power,
        "battery_v": battery_v,
        "fuel_pct": fuel_pct,
        "status": status,
        "fix_time": fix_iso,
    }

    vehicle_id = vehicle["id"]
    prev_state = store.get_live_state(vehicle_id)
    saved_state = store.upsert_live_state(vehicle_id, state)
    store.insert_history(
        {
            "vehicle_id": vehicle_id,
            "latitude": float(latitude),
            "longitude": float(longitude),
            "speed_kmh": speed_kmh,
            "course": course,
            "ignition": ignition,
            "recorded_at": fix_iso,
        }
    )

    trip = process_trip_point(
        store=store,
        vehicle_id=vehicle_id,
        lat=float(latitude),
        lon=float(longitude),
        speed_kmh=speed_kmh,
        ignition=ignition,
        recorded_at_iso=fix_iso,
    )

    safety_alerts = evaluate_safety_events(
        store=store,
        vehicle=vehicle,
        prev_state=prev_state,
        new_state=saved_state,
    )

    cache_vehicle_position(vehicle_id, saved_state)
    await broadcast_vehicle_position(
        vehicle_id,
        {
            "type": "position",
            "vehicle_id": vehicle_id,
            "latitude": float(latitude),
            "longitude": float(longitude),
            "speed_kmh": speed_kmh,
            "course": course,
            "ignition": ignition,
            "status": status,
            "fix_time": fix_iso,
            "trip_id": trip["id"] if trip else None,
        },
    )

    return {
        "status": "ok",
        "vehicle_id": vehicle_id,
        "speed_kmh": speed_kmh,
        "movement_status": status,
        "trip_id": trip["id"] if trip else None,
        "alerts_created": len(safety_alerts),
    }


@router.get("/traccar-forward")
async def traccar_forward_get(
    uniqueId: Optional[str] = Query(None),
    latitude: Optional[float] = Query(None),
    longitude: Optional[float] = Query(None),
    speed: Optional[float] = Query(None),
    fixTime: Optional[str] = Query(None),
    course: Optional[float] = Query(None),
    ignition: Optional[str] = Query(None),
    charge: Optional[str] = Query(None),
    power: Optional[str] = Query(None),
    fuel: Optional[str] = Query(None),
    secret: Optional[str] = Query(None),
    x_traccar_secret: Optional[str] = Header(None),
):
    _verify_forward_secret(x_traccar_secret, secret)
    return await handle_position(
        unique_id=uniqueId,
        latitude=latitude,
        longitude=longitude,
        speed_raw=speed,
        speed_unit="knots",
        fix_time=fixTime,
        course=course,
        ignition=_parse_optional_bool(ignition),
        ext_power=_parse_optional_bool(charge),
        battery_v=_parse_optional_float(power),
        fuel_pct=_parse_optional_float(fuel),
    )


@router.post("/traccar-forward")
async def traccar_forward_post(
    request: Request,
    secret: Optional[str] = Query(None),
    x_traccar_secret: Optional[str] = Header(None),
):
    """JSON convenience endpoint for testing and the car simulator (speed in km/h)."""
    _verify_forward_secret(x_traccar_secret, secret)
    payload = await request.json()
    return await handle_position(
        unique_id=payload.get("uniqueId") or payload.get("imei"),
        latitude=_parse_optional_float(payload.get("latitude")),
        longitude=_parse_optional_float(payload.get("longitude")),
        speed_raw=_parse_optional_float(payload.get("speed", 0.0)),
        speed_unit=str(payload.get("speedUnit", "kmh")),
        fix_time=payload.get("fixTime"),
        course=_parse_optional_float(payload.get("course")),
        ignition=_parse_optional_bool(payload.get("ignition")),
        ext_power=_parse_optional_bool(payload.get("charge")),
        battery_v=_parse_optional_float(payload.get("power")),
        fuel_pct=_parse_optional_float(payload.get("fuel")),
    )
