"""Phase 2 API routes: geofences, alert prefs, alerts, trusted contacts & FCM tokens."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from auth import get_current_user, get_verified_email, require_vehicle_owner
from rate_limit import check_rate_limit
from store import get_store

router = APIRouter()

ALLOWED_CONTACT_ALERT_TYPES = frozenset(
    {"geofence_enter", "geofence_exit", "theft", "night_guard", "tamper", "overspeed"}
)


class GeofenceCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=60)
    center_lat: float = Field(..., ge=-90, le=90)
    center_lon: float = Field(..., ge=-180, le=180)
    radius_m: int = Field(..., ge=50, le=20000)
    alert_on_enter: bool = True
    alert_on_exit: bool = True
    is_active: bool = True


class GeofenceUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=60)
    radius_m: Optional[int] = Field(None, ge=50, le=20000)
    alert_on_enter: Optional[bool] = None
    alert_on_exit: Optional[bool] = None
    is_active: Optional[bool] = None


class AlertPreferencesUpdate(BaseModel):
    overspeed_limit_kmh: Optional[float] = Field(None, ge=20, le=200)
    overspeed_enabled: Optional[bool] = None
    theft_alert_enabled: Optional[bool] = None
    tamper_alert_enabled: Optional[bool] = None
    driving_alerts_enabled: Optional[bool] = None
    night_guard_enabled: Optional[bool] = None
    night_start_hour: Optional[int] = Field(None, ge=0, le=23)
    night_end_hour: Optional[int] = Field(None, ge=0, le=23)


class TrustedContactInvite(BaseModel):
    contact_email: str = Field(..., min_length=5, max_length=120)
    contact_name: Optional[str] = Field(None, max_length=60)
    alert_types: list[str] = Field(
        default_factory=lambda: ["theft", "geofence_exit", "tamper", "night_guard"]
    )


class InviteResponse(BaseModel):
    decision: Literal["accept", "decline"]


class FcmTokenRegister(BaseModel):
    token: str = Field(..., min_length=10, max_length=400)
    language: Literal["en", "ta"] = "en"
    platform: str = Field("android", max_length=20)


# --- Geofences ---
@router.get("/vehicles/{vehicle_id}/geofences")
def list_geofences(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    return {"geofences": get_store().list_geofences(vehicle_id)}


@router.post("/vehicles/{vehicle_id}/geofences", status_code=201)
def create_geofence(vehicle_id: str, body: GeofenceCreate, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    check_rate_limit(f"gf:{user['id']}", max_requests=20, window_seconds=60)
    return get_store().create_geofence(vehicle_id, body.model_dump())


@router.patch("/vehicles/{vehicle_id}/geofences/{geofence_id}")
def update_geofence(
    vehicle_id: str,
    geofence_id: str,
    body: GeofenceUpdate,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    existing = [g for g in store.list_geofences(vehicle_id) if g["id"] == geofence_id]
    if not existing:
        raise HTTPException(status_code=404, detail="Geofence not found.")
    patch = {k: v for k, v in body.model_dump().items() if v is not None}
    return store.update_geofence(geofence_id, patch)


@router.delete("/vehicles/{vehicle_id}/geofences/{geofence_id}")
def delete_geofence(vehicle_id: str, geofence_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    existing = [g for g in store.list_geofences(vehicle_id) if g["id"] == geofence_id]
    if not existing:
        raise HTTPException(status_code=404, detail="Geofence not found.")
    store.delete_geofence(geofence_id)
    return {"status": "deleted"}


# --- Alert Preferences ---
@router.get("/vehicles/{vehicle_id}/alert-preferences")
def get_alert_prefs(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    return get_store().get_alert_preferences(vehicle_id)


@router.put("/vehicles/{vehicle_id}/alert-preferences")
def update_alert_prefs(
    vehicle_id: str,
    body: AlertPreferencesUpdate,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    patch = {k: v for k, v in body.model_dump().items() if v is not None}
    return get_store().upsert_alert_preferences(vehicle_id, patch)


# --- Owner Alerts ---
@router.get("/vehicles/{vehicle_id}/alerts")
def list_alerts(
    vehicle_id: str,
    limit: int = Query(100, ge=1, le=200),
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    alerts = get_store().list_alerts(vehicle_id, limit=limit)
    unread = sum(1 for a in alerts if not a.get("is_read"))
    return {"alerts": alerts, "unread_count": unread}


@router.post("/vehicles/{vehicle_id}/alerts/{alert_id}/read")
def mark_alert_read(vehicle_id: str, alert_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    updated = get_store().mark_alert_read(vehicle_id, alert_id)
    if not updated:
        raise HTTPException(status_code=404, detail="Alert not found.")
    return updated


@router.post("/vehicles/{vehicle_id}/alerts/read-all")
def mark_all_read(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    count = get_store().mark_all_alerts_read(vehicle_id)
    return {"marked_read": count}


# --- Trusted Family Contacts (STRICT PRIVACY: alerts + snapshot ONLY) ---
@router.get("/vehicles/{vehicle_id}/contacts")
def list_vehicle_contacts(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    return {"contacts": get_store().list_trusted_contacts(vehicle_id)}


@router.post("/vehicles/{vehicle_id}/contacts", status_code=201)
def invite_contact(
    vehicle_id: str,
    body: TrustedContactInvite,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    check_rate_limit(f"invite:{user['id']}", max_requests=10, window_seconds=60)
    email = body.contact_email.strip().lower()
    if "@" not in email or "." not in email.split("@")[-1]:
        raise HTTPException(status_code=400, detail="Enter a valid contact email address.")
    if email == str(user.get("email", "")).strip().lower():
        raise HTTPException(status_code=400, detail="You cannot invite your own account.")

    filtered_types = [t for t in body.alert_types if t in ALLOWED_CONTACT_ALERT_TYPES]
    if not filtered_types:
        raise HTTPException(status_code=400, detail="Select at least one alert type.")

    store = get_store()
    existing = [
        c
        for c in store.list_trusted_contacts(vehicle_id)
        if str(c.get("contact_email", "")).strip().lower() == email
        and c.get("status") in ("pending", "accepted")
    ]
    if existing:
        raise HTTPException(
            status_code=409,
            detail="An active or pending invite already exists for this email.",
        )

    return store.create_trusted_contact(
        {
            "vehicle_id": vehicle_id,
            "owner_id": user["id"],
            "contact_email": email,
            "contact_name": (body.contact_name or "").strip() or None,
            "contact_user_id": None,
            "status": "pending",
            "alert_types": filtered_types,
        }
    )


@router.delete("/vehicles/{vehicle_id}/contacts/{contact_id}")
def revoke_contact(vehicle_id: str, contact_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    row = store.get_trusted_contact(contact_id)
    if not row or row["vehicle_id"] != vehicle_id:
        raise HTTPException(status_code=404, detail="Trusted contact not found.")
    store.delete_trusted_contact(contact_id)
    return {"status": "revoked"}


@router.get("/contacts/invites")
def my_invites(user: dict = Depends(get_current_user)):
    verified_email = get_verified_email(user)
    if not verified_email:
        return {"invites": []}
    invites = get_store().list_invites_for_user(user["id"], verified_email)
    # Strip internal owner identifiers for clean privacy.
    safe = [
        {
            "id": i["id"],
            "contact_name": i.get("contact_name"),
            "status": i["status"],
            "alert_types": i.get("alert_types", []),
            "created_at": i.get("created_at"),
        }
        for i in invites
        if str(i.get("contact_email", "")).strip().lower() == verified_email
    ]
    return {"invites": safe}


@router.post("/contacts/invites/{contact_id}/respond")
def respond_invite(
    contact_id: str,
    body: InviteResponse,
    user: dict = Depends(get_current_user),
):
    store = get_store()
    row = store.get_trusted_contact(contact_id)
    if not row:
        raise HTTPException(status_code=404, detail="Invite not found.")

    verified_email = get_verified_email(user)
    if not verified_email:
        raise HTTPException(
            status_code=403,
            detail="Please verify your email address before responding to an invite.",
        )

    invite_email = str(row.get("contact_email") or "").strip().lower()
    if verified_email != invite_email:
        raise HTTPException(status_code=403, detail="This invite does not belong to you.")

    if row.get("status") != "pending":
        raise HTTPException(
            status_code=409,
            detail="This invite is no longer pending and cannot be changed.",
        )

    new_status = "accepted" if body.decision == "accept" else "declined"
    updated = store.update_trusted_contact(
        contact_id,
        {
            "status": new_status,
            "contact_user_id": user["id"],
            "responded_at": datetime.now(timezone.utc).isoformat(),
        },
    )
    return {"id": updated["id"], "status": updated["status"]}


@router.get("/contacts/alerts")
def shared_alerts_for_contact(user: dict = Depends(get_current_user)):
    """Return ONLY alerts shared with this accepted contact + snapshot location.

    Never exposes live tracking, location history, trip history, or vehicle docs.
    """
    alerts = get_store().list_shared_alerts_for_contact(user["id"])
    return {"alerts": alerts}


# --- FCM Device Tokens ---
@router.post("/fcm-tokens")
def register_fcm_token(body: FcmTokenRegister, user: dict = Depends(get_current_user)):
    row = get_store().upsert_fcm_token(user["id"], body.token.strip(), body.language, body.platform)
    return {"status": "registered", "id": row["id"]}


@router.delete("/fcm-tokens")
def remove_fcm_token(token: str = Query(..., min_length=10), user: dict = Depends(get_current_user)):
    get_store().delete_fcm_token(user["id"], token.strip())
    return {"status": "removed"}
