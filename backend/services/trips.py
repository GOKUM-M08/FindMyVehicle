"""Trip detection, haversine distance, status, and freshness helpers."""

from __future__ import annotations

import math
from datetime import datetime, timezone
from typing import Optional

import config


def parse_utc_iso(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        text = str(value).strip()
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        dt = datetime.fromisoformat(text)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except Exception:
        return None


def is_live_timestamp(ts: Optional[str], now: Optional[datetime] = None) -> bool:
    """True only when timestamp is within [now - 60s, now + 30s] UTC."""
    parsed = parse_utc_iso(ts)
    if parsed is None:
        return False
    ref = now or datetime.now(timezone.utc)
    diff_seconds = (ref - parsed).total_seconds()
    return -config.CLOCK_SKEW_SECONDS <= diff_seconds < config.LIVE_WINDOW_SECONDS


def compute_movement_status(
    speed_kmh: Optional[float],
    ignition: Optional[bool],
    fix_time: Optional[str],
    now: Optional[datetime] = None,
) -> str:
    """Derive moving / idle / parked / offline honestly without guessing."""
    if not is_live_timestamp(fix_time, now=now):
        return "offline"
    speed = float(speed_kmh or 0.0)
    if speed >= config.MOVING_SPEED_THRESHOLD_KMH:
        return "moving"
    if ignition is True:
        return "idle"
    return "parked"


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(min(1.0, max(0.0, a))))


def process_trip_point(
    store,
    vehicle_id: str,
    lat: float,
    lon: float,
    speed_kmh: float,
    ignition: Optional[bool],
    recorded_at_iso: str,
) -> Optional[dict]:
    """Start, update, or close trips from real incoming GPS positions."""
    moving = speed_kmh >= config.MOVING_SPEED_THRESHOLD_KMH or ignition is True
    active = store.get_active_trip(vehicle_id)
    curr_dt = parse_utc_iso(recorded_at_iso) or datetime.now(timezone.utc)

    if active is None:
        if not moving:
            return None
        return store.create_trip(
            {
                "vehicle_id": vehicle_id,
                "started_at": curr_dt.isoformat(),
                "ended_at": curr_dt.isoformat(),
                "is_active": True,
                "distance_km": 0.0,
                "duration_sec": 0,
                "avg_speed_kmh": round(speed_kmh, 2),
                "max_speed_kmh": round(speed_kmh, 2),
                "start_lat": lat,
                "start_lon": lon,
                "end_lat": lat,
                "end_lon": lon,
            }
        )

    prev_lat = active.get("end_lat")
    prev_lon = active.get("end_lon")
    start_dt = parse_utc_iso(active.get("started_at")) or curr_dt
    last_dt = parse_utc_iso(active.get("ended_at")) or start_dt

    added_km = 0.0
    if prev_lat is not None and prev_lon is not None:
        step_km = haversine_km(float(prev_lat), float(prev_lon), lat, lon)
        # Ignore tiny GPS jitter (< 5m) and impossible teleport spikes (> 50km in one step)
        if 0.005 <= step_km <= 50.0:
            added_km = step_km

    total_km = round(float(active.get("distance_km") or 0.0) + added_km, 3)
    duration_sec = max(0, int((curr_dt - start_dt).total_seconds()))
    avg_speed = round((total_km / (duration_sec / 3600.0)), 2) if duration_sec >= 10 else round(speed_kmh, 2)
    max_speed = round(max(float(active.get("max_speed_kmh") or 0.0), speed_kmh), 2)

    idle_gap = (curr_dt - last_dt).total_seconds()
    should_end = (ignition is False and speed_kmh < config.MOVING_SPEED_THRESHOLD_KMH) or (
        not moving and idle_gap >= config.TRIP_IDLE_END_SECONDS
    )

    patch = {
        "ended_at": curr_dt.isoformat(),
        "is_active": not should_end,
        "distance_km": total_km,
        "duration_sec": duration_sec,
        "avg_speed_kmh": avg_speed,
        "max_speed_kmh": max_speed,
        "end_lat": lat,
        "end_lon": lon,
    }
    return store.update_trip(active["id"], patch)
