"""Unified data access layer for Find My Vehicle (Phases 1–5).

Uses Supabase (service_role) whenever configured.
When ALLOW_LOCAL_TEST_STORE=true (strictly for pytest and offline simulator runs),
an explicit in-memory store is used.
"""

from __future__ import annotations

import hashlib
import hmac
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

import config
from database import supabase


def hash_activation_code(code: str) -> str:
    return hashlib.sha256(code.strip().upper().encode("utf-8")).hexdigest()


def verify_activation_code(raw_code: str, stored_hash: str) -> bool:
    return hmac.compare_digest(hash_activation_code(raw_code), stored_hash)


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


DEFAULT_ALERT_PREFS = {
    "overspeed_limit_kmh": 80.0,
    "overspeed_enabled": True,
    "theft_alert_enabled": True,
    "tamper_alert_enabled": True,
    "driving_alerts_enabled": False,
    "night_guard_enabled": False,
    "night_start_hour": 23,
    "night_end_hour": 5,
}


class LocalTestStore:
    """In-memory store used strictly for automated tests and offline simulator runs."""

    def __init__(self) -> None:
        self.reset()

    def reset(self) -> None:
        self.vehicles: dict[str, dict[str, Any]] = {}
        self.activation_codes: dict[str, dict[str, Any]] = {}
        self.live_state: dict[str, dict[str, Any]] = {}
        self.location_history: list[dict[str, Any]] = []
        self.trips: dict[str, dict[str, Any]] = {}
        # Phase 2
        self.geofences: dict[str, dict[str, Any]] = {}
        self.alert_prefs: dict[str, dict[str, Any]] = {}
        self.alerts: dict[str, dict[str, Any]] = {}
        self.trusted_contacts: dict[str, dict[str, Any]] = {}
        self.fcm_tokens: dict[str, dict[str, Any]] = {}
        # Phase 3
        self.fuel_prices: dict[tuple[str, str], dict[str, Any]] = {}
        self.fuel_logs: dict[str, dict[str, Any]] = {}
        self.documents: dict[str, dict[str, Any]] = {}
        self.maintenance: dict[str, dict[str, Any]] = {}
        # Phase 4
        self.diagnostics: list[dict[str, Any]] = []
        self.support_tickets: dict[str, dict[str, Any]] = {}
        # Phase 5
        self.engine_commands: dict[str, dict[str, Any]] = {}
        self.deleted_users: set[str] = set()

    # --- Phase 1: Vehicles & Tracking ---
    def seed_activation_code(self, imei: str, raw_code: str) -> dict[str, Any]:
        imei_clean = imei.strip()
        row = {
            "id": str(uuid.uuid4()),
            "imei": imei_clean,
            "code_hash": hash_activation_code(raw_code),
            "is_used": False,
            "claimed_by": None,
            "claimed_at": None,
            "created_at": _utc_now_iso(),
        }
        self.activation_codes[imei_clean] = row
        return row

    def list_vehicles_for_owner(self, owner_id: str) -> list[dict[str, Any]]:
        return sorted(
            [dict(v) for v in self.vehicles.values() if v["owner_id"] == owner_id],
            key=lambda r: r.get("created_at", ""),
        )

    def get_vehicle_by_id(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        v = self.vehicles.get(vehicle_id)
        return dict(v) if v else None

    def get_vehicle_by_imei(self, imei: str) -> Optional[dict[str, Any]]:
        clean = imei.strip()
        for v in self.vehicles.values():
            if v.get("imei") == clean:
                return dict(v)
        return None

    def create_vehicle(self, owner_id: str, data: dict[str, Any]) -> dict[str, Any]:
        vid = str(uuid.uuid4())
        now = _utc_now_iso()
        row = {
            "id": vid,
            "owner_id": owner_id,
            "name": data["name"],
            "reg_number": data.get("reg_number"),
            "make_model": data.get("make_model"),
            "fuel_type": data.get("fuel_type", "petrol"),
            "mileage_kmpl": data.get("mileage_kmpl"),
            "city": data.get("city"),
            "photo_url": data.get("photo_url"),
            "imei": None,
            "created_at": now,
            "updated_at": now,
        }
        self.vehicles[vid] = row
        return dict(row)

    def update_vehicle(self, vehicle_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.vehicles.get(vehicle_id)
        if not row:
            return None
        row.update(patch)
        row["updated_at"] = _utc_now_iso()
        return dict(row)

    def delete_vehicle(self, vehicle_id: str) -> bool:
        if vehicle_id not in self.vehicles:
            return False
        del self.vehicles[vehicle_id]
        self.live_state.pop(vehicle_id, None)
        self.location_history = [h for h in self.location_history if h["vehicle_id"] != vehicle_id]
        self.trips = {k: v for k, v in self.trips.items() if v["vehicle_id"] != vehicle_id}
        self.geofences = {k: v for k, v in self.geofences.items() if v["vehicle_id"] != vehicle_id}
        self.alerts = {k: v for k, v in self.alerts.items() if v["vehicle_id"] != vehicle_id}
        self.trusted_contacts = {k: v for k, v in self.trusted_contacts.items() if v["vehicle_id"] != vehicle_id}
        self.alert_prefs.pop(vehicle_id, None)
        self.fuel_logs = {k: v for k, v in self.fuel_logs.items() if v["vehicle_id"] != vehicle_id}
        self.documents = {k: v for k, v in self.documents.items() if v["vehicle_id"] != vehicle_id}
        self.maintenance = {k: v for k, v in self.maintenance.items() if v["vehicle_id"] != vehicle_id}
        self.diagnostics = [d for d in self.diagnostics if d["vehicle_id"] != vehicle_id]
        self.engine_commands = {k: v for k, v in self.engine_commands.items() if v["vehicle_id"] != vehicle_id}
        return True

    def get_activation_code(self, imei: str) -> Optional[dict[str, Any]]:
        row = self.activation_codes.get(imei.strip())
        return dict(row) if row else None

    def mark_activation_code_used(self, imei: str, user_id: str) -> None:
        row = self.activation_codes.get(imei.strip())
        if row:
            row["is_used"] = True
            row["claimed_by"] = user_id
            row["claimed_at"] = _utc_now_iso()

    def upsert_live_state(self, vehicle_id: str, state: dict[str, Any]) -> dict[str, Any]:
        row = {"vehicle_id": vehicle_id, **state, "updated_at": _utc_now_iso()}
        self.live_state[vehicle_id] = row
        return dict(row)

    def get_live_state(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        row = self.live_state.get(vehicle_id)
        return dict(row) if row else None

    def insert_history(self, row: dict[str, Any]) -> dict[str, Any]:
        item = {"id": str(uuid.uuid4()), **row}
        self.location_history.append(item)
        return dict(item)

    def get_history(self, vehicle_id: str, start_iso: Optional[str] = None, end_iso: Optional[str] = None, limit: int = 500) -> list[dict[str, Any]]:
        rows = [h for h in self.location_history if h["vehicle_id"] == vehicle_id]
        if start_iso:
            rows = [h for h in rows if h["recorded_at"] >= start_iso]
        if end_iso:
            rows = [h for h in rows if h["recorded_at"] <= end_iso]
        rows.sort(key=lambda h: h["recorded_at"])
        return [dict(r) for r in rows[-limit:]]

    def get_active_trip(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        for t in self.trips.values():
            if t["vehicle_id"] == vehicle_id and t.get("is_active"):
                return dict(t)
        return None

    def create_trip(self, trip: dict[str, Any]) -> dict[str, Any]:
        tid = str(uuid.uuid4())
        row = {"id": tid, "created_at": _utc_now_iso(), **trip}
        self.trips[tid] = row
        return dict(row)

    def update_trip(self, trip_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.trips.get(trip_id)
        if not row:
            return None
        row.update(patch)
        return dict(row)

    def list_trips(self, vehicle_id: str, limit: int = 50) -> list[dict[str, Any]]:
        rows = [t for t in self.trips.values() if t["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda t: t["started_at"], reverse=True)
        return [dict(r) for r in rows[:limit]]

    def get_trip(self, trip_id: str) -> Optional[dict[str, Any]]:
        row = self.trips.get(trip_id)
        return dict(row) if row else None

    # --- Phase 2: Safety ---
    def list_geofences(self, vehicle_id: str) -> list[dict[str, Any]]:
        return [dict(g) for g in self.geofences.values() if g["vehicle_id"] == vehicle_id]

    def create_geofence(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        gid = str(uuid.uuid4())
        row = {"id": gid, "vehicle_id": vehicle_id, "created_at": _utc_now_iso(), **data}
        self.geofences[gid] = row
        return dict(row)

    def update_geofence(self, geofence_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.geofences.get(geofence_id)
        if not row:
            return None
        row.update(patch)
        return dict(row)

    def delete_geofence(self, geofence_id: str) -> bool:
        return self.geofences.pop(geofence_id, None) is not None

    def get_alert_preferences(self, vehicle_id: str) -> dict[str, Any]:
        row = self.alert_prefs.get(vehicle_id)
        return dict(row) if row else {"vehicle_id": vehicle_id, **DEFAULT_ALERT_PREFS}

    def upsert_alert_preferences(self, vehicle_id: str, patch: dict[str, Any]) -> dict[str, Any]:
        curr = self.get_alert_preferences(vehicle_id)
        curr.update(patch)
        curr["updated_at"] = _utc_now_iso()
        self.alert_prefs[vehicle_id] = curr
        return dict(curr)

    def create_alert(self, data: dict[str, Any]) -> dict[str, Any]:
        aid = str(uuid.uuid4())
        row = {"id": aid, "created_at": _utc_now_iso(), **data}
        self.alerts[aid] = row
        return dict(row)

    def list_alerts(self, vehicle_id: str, limit: int = 100) -> list[dict[str, Any]]:
        rows = [a for a in self.alerts.values() if a["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda a: a["created_at"], reverse=True)
        return [dict(r) for r in rows[:limit]]

    def mark_alert_read(self, vehicle_id: str, alert_id: str) -> Optional[dict[str, Any]]:
        row = self.alerts.get(alert_id)
        if not row or row["vehicle_id"] != vehicle_id:
            return None
        row["is_read"] = True
        return dict(row)

    def mark_all_alerts_read(self, vehicle_id: str) -> int:
        count = 0
        for row in self.alerts.values():
            if row["vehicle_id"] == vehicle_id and not row.get("is_read"):
                row["is_read"] = True
                count += 1
        return count

    def list_trusted_contacts(self, vehicle_id: str) -> list[dict[str, Any]]:
        return [dict(c) for c in self.trusted_contacts.values() if c["vehicle_id"] == vehicle_id]

    def create_trusted_contact(self, data: dict[str, Any]) -> dict[str, Any]:
        cid = str(uuid.uuid4())
        row = {"id": cid, "created_at": _utc_now_iso(), "responded_at": None, **data}
        self.trusted_contacts[cid] = row
        return dict(row)

    def get_trusted_contact(self, contact_id: str) -> Optional[dict[str, Any]]:
        row = self.trusted_contacts.get(contact_id)
        return dict(row) if row else None

    def update_trusted_contact(self, contact_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.trusted_contacts.get(contact_id)
        if not row:
            return None
        row.update(patch)
        return dict(row)

    def delete_trusted_contact(self, contact_id: str) -> bool:
        return self.trusted_contacts.pop(contact_id, None) is not None

    def list_invites_for_user(self, user_id: str, email: str) -> list[dict[str, Any]]:
        em = (email or "").strip().lower()
        return [
            dict(c)
            for c in self.trusted_contacts.values()
            if c.get("contact_user_id") == user_id or (em and str(c.get("contact_email", "")).lower() == em)
        ]

    def list_shared_alerts_for_contact(self, user_id: str) -> list[dict[str, Any]]:
        accepted = [
            c
            for c in self.trusted_contacts.values()
            if c.get("contact_user_id") == user_id and c.get("status") == "accepted"
        ]
        results: list[dict[str, Any]] = []
        for c in accepted:
            allowed_types = set(c.get("alert_types") or [])
            for a in self.alerts.values():
                if a["vehicle_id"] == c["vehicle_id"] and a["type"] in allowed_types:
                    # Strictly alert text + single location snapshot ONLY.
                    results.append(
                        {
                            "id": a["id"],
                            "type": a["type"],
                            "severity": a["severity"],
                            "title_en": a["title_en"],
                            "title_ta": a["title_ta"],
                            "body_en": a["body_en"],
                            "body_ta": a["body_ta"],
                            "snapshot": a.get("data", {}),
                            "created_at": a["created_at"],
                        }
                    )
        results.sort(key=lambda r: r["created_at"], reverse=True)
        return results

    def upsert_fcm_token(self, user_id: str, token: str, language: str = "en", platform: str = "android") -> dict[str, Any]:
        row = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "token": token,
            "language": language,
            "platform": platform,
            "updated_at": _utc_now_iso(),
        }
        self.fcm_tokens[token] = row
        return dict(row)

    def delete_fcm_token(self, user_id: str, token: str) -> bool:
        row = self.fcm_tokens.get(token)
        if row and row["user_id"] == user_id:
            del self.fcm_tokens[token]
            return True
        return False

    def list_fcm_tokens(self, user_id: str) -> list[dict[str, Any]]:
        return [dict(t) for t in self.fcm_tokens.values() if t["user_id"] == user_id]

    # --- Phase 3: Ownership ---
    def save_fuel_price(self, data: dict[str, Any]) -> dict[str, Any]:
        key = (data["city"].strip().lower(), str(data["price_date"]))
        row = {"id": str(uuid.uuid4()), "fetched_at": _utc_now_iso(), **data}
        self.fuel_prices[key] = row
        return dict(row)

    def get_latest_fuel_price(self, city: str) -> Optional[dict[str, Any]]:
        target = city.strip().lower()
        matches = [r for (c, _), r in self.fuel_prices.items() if c == target]
        if not matches:
            return None
        matches.sort(key=lambda r: str(r["price_date"]), reverse=True)
        return dict(matches[0])

    def list_distinct_cities(self) -> list[str]:
        return sorted({str(v["city"]).strip() for v in self.vehicles.values() if v.get("city")})

    def create_fuel_log(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        fid = str(uuid.uuid4())
        row = {"id": fid, "vehicle_id": vehicle_id, "logged_at": data.get("logged_at") or _utc_now_iso(), **data}
        self.fuel_logs[fid] = row
        return dict(row)

    def list_fuel_logs(self, vehicle_id: str) -> list[dict[str, Any]]:
        rows = [f for f in self.fuel_logs.values() if f["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda f: f["logged_at"], reverse=True)
        return [dict(r) for r in rows]

    def delete_fuel_log(self, vehicle_id: str, log_id: str) -> bool:
        row = self.fuel_logs.get(log_id)
        if row and row["vehicle_id"] == vehicle_id:
            del self.fuel_logs[log_id]
            return True
        return False

    def create_document(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        did = str(uuid.uuid4())
        row = {"id": did, "vehicle_id": vehicle_id, "created_at": _utc_now_iso(), **data}
        self.documents[did] = row
        return dict(row)

    def list_documents(self, vehicle_id: str) -> list[dict[str, Any]]:
        rows = [d for d in self.documents.values() if d["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda d: str(d["expiry_date"]))
        return [dict(r) for r in rows]

    def delete_document(self, vehicle_id: str, doc_id: str) -> bool:
        row = self.documents.get(doc_id)
        if row and row["vehicle_id"] == vehicle_id:
            del self.documents[doc_id]
            return True
        return False

    def create_maintenance(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        mid = str(uuid.uuid4())
        row = {"id": mid, "vehicle_id": vehicle_id, "is_done": False, "created_at": _utc_now_iso(), **data}
        self.maintenance[mid] = row
        return dict(row)

    def list_maintenance(self, vehicle_id: str) -> list[dict[str, Any]]:
        rows = [m for m in self.maintenance.values() if m["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda m: (bool(m.get("is_done")), str(m.get("due_date") or "9999-12-31")))
        return [dict(r) for r in rows]

    def update_maintenance(self, vehicle_id: str, rem_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.maintenance.get(rem_id)
        if not row or row["vehicle_id"] != vehicle_id:
            return None
        row.update(patch)
        return dict(row)

    def delete_maintenance(self, vehicle_id: str, rem_id: str) -> bool:
        row = self.maintenance.get(rem_id)
        if row and row["vehicle_id"] == vehicle_id:
            del self.maintenance[rem_id]
            return True
        return False

    # --- Phase 4: Smart & Support ---
    def list_diagnostics(self, vehicle_id: str) -> list[dict[str, Any]]:
        rows = [d for d in self.diagnostics if d["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda d: d["recorded_at"], reverse=True)
        return [dict(r) for r in rows]

    def create_support_ticket(self, user_id: str, data: dict[str, Any]) -> dict[str, Any]:
        tid = str(uuid.uuid4())
        row = {"id": tid, "user_id": user_id, "status": "open", "created_at": _utc_now_iso(), **data}
        self.support_tickets[tid] = row
        return dict(row)

    def list_support_tickets(self, user_id: str) -> list[dict[str, Any]]:
        rows = [t for t in self.support_tickets.values() if t["user_id"] == user_id]
        rows.sort(key=lambda t: t["created_at"], reverse=True)
        return [dict(r) for r in rows]

    def delete_user_account(self, user_id: str) -> dict[str, int]:
        vids = [v["id"] for v in self.vehicles.values() if v["owner_id"] == user_id]
        for vid in vids:
            self.delete_vehicle(vid)
        self.fcm_tokens = {k: v for k, v in self.fcm_tokens.items() if v["user_id"] != user_id}
        self.support_tickets = {k: v for k, v in self.support_tickets.items() if v["user_id"] != user_id}
        self.deleted_users.add(user_id)
        return {"deleted_vehicles": len(vids)}

    # --- Phase 5: Engine Commands ---
    def create_engine_command(self, data: dict[str, Any]) -> dict[str, Any]:
        cid = str(uuid.uuid4())
        row = {"id": cid, "requested_at": _utc_now_iso(), "completed_at": None, **data}
        self.engine_commands[cid] = row
        return dict(row)

    def update_engine_command(self, command_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        row = self.engine_commands.get(command_id)
        if not row:
            return None
        row.update(patch)
        return dict(row)

    def get_engine_command(self, command_id: str) -> Optional[dict[str, Any]]:
        row = self.engine_commands.get(command_id)
        return dict(row) if row else None

    def list_engine_commands(self, vehicle_id: str) -> list[dict[str, Any]]:
        rows = [c for c in self.engine_commands.values() if c["vehicle_id"] == vehicle_id]
        rows.sort(key=lambda c: c["requested_at"], reverse=True)
        return [dict(r) for r in rows]


class SupabaseStore:
    """Production store backed by Supabase (service_role key)."""

    def list_vehicles_for_owner(self, owner_id: str) -> list[dict[str, Any]]:
        return (supabase.table("vehicles").select("*").eq("owner_id", owner_id).order("created_at").execute()).data or []

    def get_vehicle_by_id(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("vehicles").select("*").eq("id", vehicle_id).limit(1).execute()
        return res.data[0] if res.data else None

    def get_vehicle_by_imei(self, imei: str) -> Optional[dict[str, Any]]:
        res = supabase.table("vehicles").select("*").eq("imei", imei.strip()).limit(1).execute()
        return res.data[0] if res.data else None

    def create_vehicle(self, owner_id: str, data: dict[str, Any]) -> dict[str, Any]:
        payload = {
            "owner_id": owner_id,
            "name": data["name"],
            "reg_number": data.get("reg_number"),
            "make_model": data.get("make_model"),
            "fuel_type": data.get("fuel_type", "petrol"),
            "mileage_kmpl": data.get("mileage_kmpl"),
            "city": data.get("city"),
            "photo_url": data.get("photo_url"),
        }
        return supabase.table("vehicles").insert(payload).execute().data[0]

    def update_vehicle(self, vehicle_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("vehicles").update({**patch, "updated_at": _utc_now_iso()}).eq("id", vehicle_id).execute()
        return res.data[0] if res.data else None

    def delete_vehicle(self, vehicle_id: str) -> bool:
        return bool(supabase.table("vehicles").delete().eq("id", vehicle_id).execute().data)

    def get_activation_code(self, imei: str) -> Optional[dict[str, Any]]:
        res = supabase.table("device_activation_codes").select("*").eq("imei", imei.strip()).limit(1).execute()
        return res.data[0] if res.data else None

    def mark_activation_code_used(self, imei: str, user_id: str) -> None:
        supabase.table("device_activation_codes").update(
            {"is_used": True, "claimed_by": user_id, "claimed_at": _utc_now_iso()}
        ).eq("imei", imei.strip()).execute()

    def upsert_live_state(self, vehicle_id: str, state: dict[str, Any]) -> dict[str, Any]:
        payload = {"vehicle_id": vehicle_id, **state, "updated_at": _utc_now_iso()}
        res = supabase.table("vehicle_live_state").upsert(payload, on_conflict="vehicle_id").execute()
        return res.data[0] if res.data else payload

    def get_live_state(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("vehicle_live_state").select("*").eq("vehicle_id", vehicle_id).limit(1).execute()
        return res.data[0] if res.data else None

    def insert_history(self, row: dict[str, Any]) -> dict[str, Any]:
        res = supabase.table("location_history").insert(row).execute()
        return res.data[0] if res.data else row

    def get_history(self, vehicle_id: str, start_iso: Optional[str] = None, end_iso: Optional[str] = None, limit: int = 500) -> list[dict[str, Any]]:
        q = supabase.table("location_history").select("*").eq("vehicle_id", vehicle_id)
        if start_iso:
            q = q.gte("recorded_at", start_iso)
        if end_iso:
            q = q.lte("recorded_at", end_iso)
        return q.order("recorded_at", desc=False).limit(limit).execute().data or []

    def get_active_trip(self, vehicle_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("trips").select("*").eq("vehicle_id", vehicle_id).eq("is_active", True).order("started_at", desc=True).limit(1).execute()
        return res.data[0] if res.data else None

    def create_trip(self, trip: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("trips").insert(trip).execute().data[0]

    def update_trip(self, trip_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("trips").update(patch).eq("id", trip_id).execute()
        return res.data[0] if res.data else None

    def list_trips(self, vehicle_id: str, limit: int = 50) -> list[dict[str, Any]]:
        return supabase.table("trips").select("*").eq("vehicle_id", vehicle_id).order("started_at", desc=True).limit(limit).execute().data or []

    def get_trip(self, trip_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("trips").select("*").eq("id", trip_id).limit(1).execute()
        return res.data[0] if res.data else None

    def list_geofences(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("geofences").select("*").eq("vehicle_id", vehicle_id).execute().data or []

    def create_geofence(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("geofences").insert({"vehicle_id": vehicle_id, **data}).execute().data[0]

    def update_geofence(self, geofence_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("geofences").update(patch).eq("id", geofence_id).execute()
        return res.data[0] if res.data else None

    def delete_geofence(self, geofence_id: str) -> bool:
        return bool(supabase.table("geofences").delete().eq("id", geofence_id).execute().data)

    def get_alert_preferences(self, vehicle_id: str) -> dict[str, Any]:
        res = supabase.table("alert_preferences").select("*").eq("vehicle_id", vehicle_id).limit(1).execute()
        return res.data[0] if res.data else {"vehicle_id": vehicle_id, **DEFAULT_ALERT_PREFS}

    def upsert_alert_preferences(self, vehicle_id: str, patch: dict[str, Any]) -> dict[str, Any]:
        payload = {"vehicle_id": vehicle_id, **patch, "updated_at": _utc_now_iso()}
        return supabase.table("alert_preferences").upsert(payload, on_conflict="vehicle_id").execute().data[0]

    def create_alert(self, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("alerts").insert(data).execute().data[0]

    def list_alerts(self, vehicle_id: str, limit: int = 100) -> list[dict[str, Any]]:
        return supabase.table("alerts").select("*").eq("vehicle_id", vehicle_id).order("created_at", desc=True).limit(limit).execute().data or []

    def mark_alert_read(self, vehicle_id: str, alert_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("alerts").update({"is_read": True}).eq("vehicle_id", vehicle_id).eq("id", alert_id).execute()
        return res.data[0] if res.data else None

    def mark_all_alerts_read(self, vehicle_id: str) -> int:
        res = supabase.table("alerts").update({"is_read": True}).eq("vehicle_id", vehicle_id).eq("is_read", False).execute()
        return len(res.data or [])

    def list_trusted_contacts(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("trusted_contacts").select("*").eq("vehicle_id", vehicle_id).execute().data or []

    def create_trusted_contact(self, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("trusted_contacts").insert(data).execute().data[0]

    def get_trusted_contact(self, contact_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("trusted_contacts").select("*").eq("id", contact_id).limit(1).execute()
        return res.data[0] if res.data else None

    def update_trusted_contact(self, contact_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("trusted_contacts").update(patch).eq("id", contact_id).execute()
        return res.data[0] if res.data else None

    def delete_trusted_contact(self, contact_id: str) -> bool:
        return bool(supabase.table("trusted_contacts").delete().eq("id", contact_id).execute().data)

    def list_invites_for_user(self, user_id: str, email: str) -> list[dict[str, Any]]:
        rows = supabase.table("trusted_contacts").select("*").eq("contact_email", email.strip().lower()).execute().data or []
        by_id = supabase.table("trusted_contacts").select("*").eq("contact_user_id", user_id).execute().data or []
        seen = {r["id"]: r for r in rows}
        for r in by_id:
            seen[r["id"]] = r
        return list(seen.values())

    def list_shared_alerts_for_contact(self, user_id: str) -> list[dict[str, Any]]:
        accepted = supabase.table("trusted_contacts").select("vehicle_id,alert_types").eq("contact_user_id", user_id).eq("status", "accepted").execute().data or []
        results: list[dict[str, Any]] = []
        for c in accepted:
            allowed = set(c.get("alert_types") or [])
            rows = supabase.table("alerts").select("id,type,severity,title_en,title_ta,body_en,body_ta,data,created_at").eq("vehicle_id", c["vehicle_id"]).order("created_at", desc=True).limit(50).execute().data or []
            for a in rows:
                if a["type"] in allowed:
                    results.append({
                        "id": a["id"],
                        "type": a["type"],
                        "severity": a["severity"],
                        "title_en": a["title_en"],
                        "title_ta": a["title_ta"],
                        "body_en": a["body_en"],
                        "body_ta": a["body_ta"],
                        "snapshot": a.get("data", {}),
                        "created_at": a["created_at"],
                    })
        results.sort(key=lambda r: r["created_at"], reverse=True)
        return results

    def upsert_fcm_token(self, user_id: str, token: str, language: str = "en", platform: str = "android") -> dict[str, Any]:
        payload = {"user_id": user_id, "token": token, "language": language, "platform": platform, "updated_at": _utc_now_iso()}
        return supabase.table("fcm_tokens").upsert(payload, on_conflict="token").execute().data[0]

    def delete_fcm_token(self, user_id: str, token: str) -> bool:
        return bool(supabase.table("fcm_tokens").delete().eq("user_id", user_id).eq("token", token).execute().data)

    def list_fcm_tokens(self, user_id: str) -> list[dict[str, Any]]:
        return supabase.table("fcm_tokens").select("*").eq("user_id", user_id).execute().data or []

    def save_fuel_price(self, data: dict[str, Any]) -> dict[str, Any]:
        payload = {**data, "fetched_at": _utc_now_iso()}
        return supabase.table("fuel_prices").upsert(payload, on_conflict="city,price_date").execute().data[0]

    def get_latest_fuel_price(self, city: str) -> Optional[dict[str, Any]]:
        res = supabase.table("fuel_prices").select("*").ilike("city", city.strip()).order("price_date", desc=True).limit(1).execute()
        return res.data[0] if res.data else None

    def list_distinct_cities(self) -> list[str]:
        rows = supabase.table("vehicles").select("city").execute().data or []
        return sorted({str(r["city"]).strip() for r in rows if r.get("city")})

    def create_fuel_log(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("fuel_logs").insert({"vehicle_id": vehicle_id, **data}).execute().data[0]

    def list_fuel_logs(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("fuel_logs").select("*").eq("vehicle_id", vehicle_id).order("logged_at", desc=True).execute().data or []

    def delete_fuel_log(self, vehicle_id: str, log_id: str) -> bool:
        return bool(supabase.table("fuel_logs").delete().eq("vehicle_id", vehicle_id).eq("id", log_id).execute().data)

    def create_document(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("vehicle_documents").insert({"vehicle_id": vehicle_id, **data}).execute().data[0]

    def list_documents(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("vehicle_documents").select("*").eq("vehicle_id", vehicle_id).order("expiry_date").execute().data or []

    def delete_document(self, vehicle_id: str, doc_id: str) -> bool:
        return bool(supabase.table("vehicle_documents").delete().eq("vehicle_id", vehicle_id).eq("id", doc_id).execute().data)

    def create_maintenance(self, vehicle_id: str, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("maintenance_reminders").insert({"vehicle_id": vehicle_id, **data}).execute().data[0]

    def list_maintenance(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("maintenance_reminders").select("*").eq("vehicle_id", vehicle_id).order("due_date").execute().data or []

    def update_maintenance(self, vehicle_id: str, rem_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("maintenance_reminders").update(patch).eq("vehicle_id", vehicle_id).eq("id", rem_id).execute()
        return res.data[0] if res.data else None

    def delete_maintenance(self, vehicle_id: str, rem_id: str) -> bool:
        return bool(supabase.table("maintenance_reminders").delete().eq("vehicle_id", vehicle_id).eq("id", rem_id).execute().data)

    def list_diagnostics(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("vehicle_diagnostics").select("*").eq("vehicle_id", vehicle_id).order("recorded_at", desc=True).limit(50).execute().data or []

    def create_support_ticket(self, user_id: str, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("support_tickets").insert({"user_id": user_id, **data}).execute().data[0]

    def list_support_tickets(self, user_id: str) -> list[dict[str, Any]]:
        return supabase.table("support_tickets").select("*").eq("user_id", user_id).order("created_at", desc=True).execute().data or []

    def delete_user_account(self, user_id: str) -> dict[str, int]:
        vids = [r["id"] for r in self.list_vehicles_for_owner(user_id)]
        supabase.auth.admin.delete_user(user_id)
        return {"deleted_vehicles": len(vids)}

    def create_engine_command(self, data: dict[str, Any]) -> dict[str, Any]:
        return supabase.table("engine_commands").insert(data).execute().data[0]

    def update_engine_command(self, command_id: str, patch: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = supabase.table("engine_commands").update(patch).eq("id", command_id).execute()
        return res.data[0] if res.data else None

    def get_engine_command(self, command_id: str) -> Optional[dict[str, Any]]:
        res = supabase.table("engine_commands").select("*").eq("id", command_id).limit(1).execute()
        return res.data[0] if res.data else None

    def list_engine_commands(self, vehicle_id: str) -> list[dict[str, Any]]:
        return supabase.table("engine_commands").select("*").eq("vehicle_id", vehicle_id).order("requested_at", desc=True).limit(50).execute().data or []


_local_store = LocalTestStore()


def get_store():
    if supabase is not None:
        return SupabaseStore()
    if config.ALLOW_LOCAL_TEST_STORE:
        return _local_store
    raise RuntimeError(
        "Supabase is not configured and ALLOW_LOCAL_TEST_STORE is false. "
        "Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in backend/.env."
    )


def get_local_test_store() -> LocalTestStore:
    return _local_store
