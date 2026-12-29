"""Phase 2 safety & alert rule engine.

Rules are strictly honest:
- Tamper alert fires ONLY when the GPS tracker reports ext_power=False.
- Harsh braking / sudden acceleration are explicitly labelled as GPS speed-delta
  estimates and only run when enabled in alert_preferences.
- Every alert embeds a single location snapshot inside `data` so accepted
  trusted contacts never need live tracking or trip history access.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any, Optional

from notification_messages import build_alert_text
from notifications import send_token_alert
from services.trips import haversine_km, parse_utc_iso

IST_OFFSET = timedelta(hours=5, minutes=30)

# Thresholds for GPS speed-delta estimates (km/h per second)
HARSH_BRAKE_KMH_PER_S = -12.0
SUDDEN_ACCEL_KMH_PER_S = 11.0


def _is_in_night_window(dt_utc: datetime, start_hour: int, end_hour: int) -> bool:
    ist_hour = (dt_utc + IST_OFFSET).hour
    if start_hour == end_hour:
        return False
    if start_hour < end_hour:
        return start_hour <= ist_hour < end_hour
    return ist_hour >= start_hour or ist_hour < end_hour


def _emit_alert(
    store,
    vehicle: dict[str, Any],
    event_type: str,
    severity: str,
    snapshot: dict[str, Any],
    vars_dict: dict[str, Any],
) -> dict[str, Any]:
    title_en, title_ta, body_en, body_ta = build_alert_text(event_type, {"vehicle": vehicle["name"], **vars_dict})
    alert = store.create_alert(
        {
            "vehicle_id": vehicle["id"],
            "type": event_type,
            "severity": severity,
            "title_en": title_en,
            "title_ta": title_ta,
            "body_en": body_en,
            "body_ta": body_ta,
            "data": snapshot,
            "is_read": False,
        }
    )

    # Best-effort FCM delivery to owner and accepted contacts matching event_type
    recipient_ids: set[str] = {str(vehicle["owner_id"])}
    for c in store.list_trusted_contacts(vehicle["id"]):
        if (
            c.get("status") == "accepted"
            and c.get("contact_user_id")
            and event_type in (c.get("alert_types") or [])
        ):
            recipient_ids.add(str(c["contact_user_id"]))

    for uid in recipient_ids:
        for tok in store.list_fcm_tokens(uid):
            lang = tok.get("language", "en")
            send_token_alert(
                token=tok["token"],
                title=title_ta if lang == "ta" else title_en,
                body=body_ta if lang == "ta" else body_en,
                severity=severity,
                lang=lang,
                data={"alert_id": alert["id"], "type": event_type, "lat": snapshot.get("lat"), "lon": snapshot.get("lon")},
            )
    return alert


def evaluate_safety_events(
    store,
    vehicle: dict[str, Any],
    prev_state: Optional[dict[str, Any]],
    new_state: dict[str, Any],
) -> list[dict[str, Any]]:
    """Evaluate all safety rules for a fresh GPS position and return created alerts."""
    created: list[dict[str, Any]] = []
    vid = vehicle["id"]
    lat = new_state.get("latitude")
    lon = new_state.get("longitude")
    if lat is None or lon is None:
        return created

    speed = float(new_state.get("speed_kmh") or 0.0)
    ignition = new_state.get("ignition")
    ext_power = new_state.get("ext_power")
    fix_iso = new_state.get("fix_time") or datetime.now(timezone.utc).isoformat()
    fix_dt = parse_utc_iso(fix_iso) or datetime.now(timezone.utc)

    prefs = store.get_alert_preferences(vid)
    snapshot = {
        "lat": float(lat),
        "lon": float(lon),
        "captured_at": fix_iso,
        "speed_kmh": round(speed, 1),
    }

    # 1. Geofence enter / exit transitions
    if prev_state and prev_state.get("latitude") is not None and prev_state.get("longitude") is not None:
        plat = float(prev_state["latitude"])
        plon = float(prev_state["longitude"])
        for gf in store.list_geofences(vid):
            if not gf.get("is_active", True):
                continue
            clat, clon = float(gf["center_lat"]), float(gf["center_lon"])
            radius_km = float(gf["radius_m"]) / 1000.0
            was_inside = haversine_km(plat, plon, clat, clon) <= radius_km
            is_inside = haversine_km(float(lat), float(lon), clat, clon) <= radius_km
            if not was_inside and is_inside and gf.get("alert_on_enter", True):
                created.append(
                    _emit_alert(
                        store,
                        vehicle,
                        "geofence_enter",
                        "info",
                        {**snapshot, "geofence_id": gf["id"], "geofence_name": gf["name"]},
                        {"zone": gf["name"]},
                    )
                )
            elif was_inside and not is_inside and gf.get("alert_on_exit", True):
                created.append(
                    _emit_alert(
                        store,
                        vehicle,
                        "geofence_exit",
                        "warning",
                        {**snapshot, "geofence_id": gf["id"], "geofence_name": gf["name"]},
                        {"zone": gf["name"]},
                    )
                )

    # 2. Unexpected movement (theft) — moving while ignition explicitly OFF
    if prefs.get("theft_alert_enabled", True) and ignition is False and speed >= 5.0:
        prev_was_theft = bool(prev_state and prev_state.get("ignition") is False and float(prev_state.get("speed_kmh") or 0) >= 5.0)
        if not prev_was_theft:
            created.append(
                _emit_alert(store, vehicle, "theft", "critical", snapshot, {"speed": round(speed, 1)})
            )

    # 3. Night-Guard curfew window alert (IST)
    if (
        prefs.get("night_guard_enabled", False)
        and speed >= 5.0
        and _is_in_night_window(fix_dt, int(prefs.get("night_start_hour", 23)), int(prefs.get("night_end_hour", 5)))
    ):
        prev_moving = bool(prev_state and float(prev_state.get("speed_kmh") or 0) >= 5.0)
        if not prev_moving:
            created.append(
                _emit_alert(store, vehicle, "night_guard", "warning", snapshot, {"speed": round(speed, 1)})
            )

    # 4. External power disconnected / tamper (only if tracker sends ext_power)
    if prefs.get("tamper_alert_enabled", True) and ext_power is False:
        if prev_state is None or prev_state.get("ext_power") is not False:
            created.append(
                _emit_alert(store, vehicle, "tamper", "critical", {**snapshot, "source": "tracker_power_flag"}, {})
            )

    # 5. Overspeed
    limit = float(prefs.get("overspeed_limit_kmh", 80.0))
    if prefs.get("overspeed_enabled", True) and speed > limit:
        prev_over = bool(prev_state and float(prev_state.get("speed_kmh") or 0) > limit)
        if not prev_over:
            created.append(
                _emit_alert(
                    store,
                    vehicle,
                    "overspeed",
                    "warning",
                    snapshot,
                    {"speed": round(speed, 1), "limit": round(limit)},
                )
            )

    # 6. Harsh braking & sudden acceleration (GPS delta estimate, only if enabled)
    if prefs.get("driving_alerts_enabled", False) and prev_state and prev_state.get("fix_time"):
        prev_dt = parse_utc_iso(prev_state["fix_time"])
        if prev_dt is not None:
            dt_sec = (fix_dt - prev_dt).total_seconds()
            if 1.0 <= dt_sec <= 15.0:
                delta_per_s = (speed - float(prev_state.get("speed_kmh") or 0.0)) / dt_sec
                if delta_per_s <= HARSH_BRAKE_KMH_PER_S:
                    created.append(
                        _emit_alert(
                            store,
                            vehicle,
                            "harsh_braking",
                            "warning",
                            {**snapshot, "source": "gps_delta_estimate"},
                            {"delta": round(delta_per_s, 1)},
                        )
                    )
                elif delta_per_s >= SUDDEN_ACCEL_KMH_PER_S:
                    created.append(
                        _emit_alert(
                            store,
                            vehicle,
                            "sudden_accel",
                            "warning",
                            {**snapshot, "source": "gps_delta_estimate"},
                            {"delta": round(delta_per_s, 1)},
                        )
                    )

    return created
