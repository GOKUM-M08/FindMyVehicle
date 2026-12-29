"""Live location, history trail, and trip history endpoints (owner-only)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query

from auth import get_current_user, require_vehicle_owner
from services.trips import compute_movement_status, is_live_timestamp
from store import get_store

router = APIRouter()


@router.get("/{vehicle_id}/live")
def get_live_state(vehicle_id: str, user: dict = Depends(get_current_user)):
    """Return latest GPS reading with honest freshness status."""
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    state = store.get_live_state(vehicle_id)

    if not vehicle.get("imei"):
        return {
            "vehicle_id": vehicle_id,
            "linked": False,
            "is_live": False,
            "status": "not_linked",
            "latitude": None,
            "longitude": None,
            "speed_kmh": None,
            "course": None,
            "ignition": None,
            "ext_power": None,
            "battery_v": None,
            "fuel_pct": None,
            "fix_time": None,
            "updated_at": None,
        }

    if not state:
        return {
            "vehicle_id": vehicle_id,
            "linked": True,
            "is_live": False,
            "status": "offline",
            "latitude": None,
            "longitude": None,
            "speed_kmh": None,
            "course": None,
            "ignition": None,
            "ext_power": None,
            "battery_v": None,
            "fuel_pct": None,
            "fix_time": None,
            "updated_at": None,
        }

    fix_time = state.get("fix_time")
    is_live = is_live_timestamp(fix_time)
    status = compute_movement_status(
        speed_kmh=state.get("speed_kmh"),
        ignition=state.get("ignition"),
        fix_time=fix_time,
    )

    return {
        "vehicle_id": vehicle_id,
        "linked": True,
        "is_live": is_live,
        "status": status,
        "latitude": state.get("latitude"),
        "longitude": state.get("longitude"),
        "speed_kmh": state.get("speed_kmh") if is_live else None,
        "last_known_speed_kmh": state.get("speed_kmh"),
        "course": state.get("course"),
        "ignition": state.get("ignition"),
        "ext_power": state.get("ext_power"),
        "battery_v": state.get("battery_v"),
        "fuel_pct": state.get("fuel_pct"),
        "fix_time": fix_time,
        "updated_at": state.get("updated_at"),
    }


@router.get("/{vehicle_id}/summary")
def get_today_summary(vehicle_id: str, user: dict = Depends(get_current_user)):
    """Today's real summary: trips, distance, unread alerts, Estimate fuel cost & next renewal."""
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    trips = store.list_trips(vehicle_id, limit=100)
    today_prefix = datetime.now(timezone.utc).date().isoformat()
    today_trips = [t for t in trips if str(t.get("started_at", "")).startswith(today_prefix)]
    total_km = round(sum(float(t.get("distance_km") or 0.0) for t in today_trips), 2)

    alerts = store.list_alerts(vehicle_id, limit=100)
    unread_alerts = sum(1 for a in alerts if not a.get("is_read"))

    fuel_estimate = None
    city = (vehicle.get("city") or "").strip()
    mileage = vehicle.get("mileage_kmpl")
    if city and mileage:
        fp = store.get_latest_fuel_price(city)
        if fp:
            unit_price = fp.get("diesel_price") if vehicle.get("fuel_type") == "diesel" else fp.get("petrol_price")
            if unit_price:
                fuel_estimate = round((total_km / float(mileage)) * float(unit_price), 2)

    docs = store.list_documents(vehicle_id)
    next_renewal = f"{docs[0]['doc_type'].upper()} • {docs[0]['expiry_date']}" if docs else None

    return {
        "vehicle_id": vehicle_id,
        "date_utc": today_prefix,
        "trip_count": len(today_trips),
        "distance_km": total_km,
        "fuel_cost_estimate": fuel_estimate,
        "alerts_count": unread_alerts,
        "next_renewal": next_renewal,
    }


@router.get("/{vehicle_id}/history")
def get_location_history(
    vehicle_id: str,
    start: Optional[str] = Query(None),
    end: Optional[str] = Query(None),
    limit: int = Query(500, ge=1, le=2000),
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    points = get_store().get_history(vehicle_id, start_iso=start, end_iso=end, limit=limit)
    return {"vehicle_id": vehicle_id, "points": points}


@router.get("/{vehicle_id}/trips")
def list_trips(
    vehicle_id: str,
    limit: int = Query(50, ge=1, le=200),
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    trips = get_store().list_trips(vehicle_id, limit=limit)
    return {"vehicle_id": vehicle_id, "trips": trips}


@router.get("/{vehicle_id}/trips/{trip_id}")
def get_trip_detail(
    vehicle_id: str,
    trip_id: str,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    trip = store.get_trip(trip_id)
    if not trip or trip.get("vehicle_id") != vehicle_id:
        raise HTTPException(status_code=404, detail="Trip not found.")
    points = store.get_history(
        vehicle_id,
        start_iso=trip.get("started_at"),
        end_iso=trip.get("ended_at"),
        limit=1000,
    )
    return {"trip": trip, "points": points}
