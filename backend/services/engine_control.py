"""Phase 5 safety-interlocked remote engine cut-off / restore logic.

STRICT RULES:
1. Disabled by default (`ENGINE_CUTOFF_ENABLED=false`) until a real relay is
   fitted by a qualified installer and tested on a bench relay first.
2. Cut-off is allowed ONLY when a fresh reading (<= 60s old) proves:
     speed_kmh == 0 AND ignition is False.
3. Missing, stale, offline, moving, or ignition-on readings are REFUSED
   immediately, audited, and NEVER queued for later execution.
4. Status becomes `"done"` ONLY after the GPS tracker explicitly replies.
"""

from __future__ import annotations

import os
from datetime import datetime, timezone
from typing import Any

from services.trips import is_live_timestamp


def is_engine_cutoff_enabled() -> bool:
    return os.getenv("ENGINE_CUTOFF_ENABLED", "false").strip().lower() in ("1", "true", "yes")


def is_simulation_mode() -> bool:
    return os.getenv("ENGINE_CUTOFF_SIMULATION", "false").strip().lower() in ("1", "true", "yes")


def _refuse(store, vehicle_id: str, user_id: str, action: str, live: dict | None, reason: str) -> dict[str, Any]:
    return store.create_engine_command(
        {
            "vehicle_id": vehicle_id,
            "requested_by": user_id,
            "action": action,
            "speed_at_request": live.get("speed_kmh") if live else None,
            "ignition_at_request": live.get("ignition") if live else None,
            "status": "refused",
            "refusal_reason": reason,
            "tracker_reply": None,
            "is_simulation": is_simulation_mode(),
        }
    )


def request_engine_action(
    store,
    vehicle: dict[str, Any],
    user_id: str,
    action: str,
    confirmed: bool,
    password_reverified: bool,
) -> dict[str, Any]:
    vid = vehicle["id"]
    live = store.get_live_state(vid)

    if not is_engine_cutoff_enabled():
        return _refuse(store, vid, user_id, action, live, "Engine control is disabled until relay testing is complete.")

    if not confirmed or not password_reverified:
        return _refuse(store, vid, user_id, action, live, "Password re-verification and explicit confirmation are required.")

    if not vehicle.get("imei"):
        return _refuse(store, vid, user_id, action, live, "No GPS tracker linked to this vehicle.")

    if not live or not is_live_timestamp(live.get("fix_time")):
        return _refuse(store, vid, user_id, action, live, "Tracker data is missing or stale. Command refused and never queued.")

    if action == "cutoff":
        speed = live.get("speed_kmh")
        ignition = live.get("ignition")
        if speed is None or ignition is None:
            return _refuse(store, vid, user_id, action, live, "Missing speed or ignition reading. Command refused and never queued.")
        if float(speed) > 0:
            return _refuse(store, vid, user_id, action, live, f"Vehicle is moving ({speed} km/h). Engine cut-off is strictly forbidden while moving.")
        if ignition is not False:
            return _refuse(store, vid, user_id, action, live, "Ignition is ON. Engine cut-off blocks the next start only — never stops a running car.")

    # Never mark "done" until the tracker replies!
    return store.create_engine_command(
        {
            "vehicle_id": vid,
            "requested_by": user_id,
            "action": action,
            "speed_at_request": live.get("speed_kmh"),
            "ignition_at_request": live.get("ignition"),
            "status": "pending_reply",
            "refusal_reason": None,
            "tracker_reply": None,
            "is_simulation": is_simulation_mode(),
        }
    )


def record_tracker_reply(store, command_id: str, reply_text: str, succeeded: bool = True) -> dict[str, Any] | None:
    return store.update_engine_command(
        command_id,
        {
            "status": "done" if succeeded else "failed",
            "tracker_reply": reply_text.strip(),
            "completed_at": datetime.now(timezone.utc).isoformat(),
        },
    )
