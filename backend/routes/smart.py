"""Phase 4 API routes: assistant data, rule-based risk warnings, diagnostics,
help FAQ / support tickets, account data export, and account deletion."""

from __future__ import annotations

from datetime import date, datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from auth import get_current_user, require_vehicle_owner
from rate_limit import check_rate_limit
from services.trips import is_live_timestamp
from store import get_store

router = APIRouter()


class TicketCreate(BaseModel):
    vehicle_id: Optional[str] = None
    subject: str = Field(..., min_length=3, max_length=100)
    message: str = Field(..., min_length=5, max_length=1500)


class DeleteAccountRequest(BaseModel):
    confirm_text: str = Field(..., min_length=1, max_length=20)


# --- Voice Assistant Structured Summary (owner-only, zero paid AI) ---
@router.get("/vehicles/{vehicle_id}/assistant-summary")
def assistant_summary(vehicle_id: str, user: dict = Depends(get_current_user)):
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    live = store.get_live_state(vehicle_id)
    trips = store.list_trips(vehicle_id, limit=5)
    alerts = store.list_alerts(vehicle_id, limit=20)
    docs = store.list_documents(vehicle_id)
    city = (vehicle.get("city") or "").strip()
    fuel_row = store.get_latest_fuel_price(city) if city else None

    last_trip = trips[0] if trips else None
    next_doc = docs[0] if docs else None
    unread_alerts = sum(1 for a in alerts if not a.get("is_read"))

    return {
        "vehicle_name": vehicle["name"],
        "is_live": bool(live and is_live_timestamp(live.get("fix_time"))),
        "latitude": live.get("latitude") if live else None,
        "longitude": live.get("longitude") if live else None,
        "speed_kmh": live.get("speed_kmh") if (live and is_live_timestamp(live.get("fix_time"))) else None,
        "last_trip_km": last_trip.get("distance_km") if last_trip else None,
        "last_trip_duration_sec": last_trip.get("duration_sec") if last_trip else None,
        "unread_alerts": unread_alerts,
        "latest_alert_en": alerts[0]["title_en"] if alerts else None,
        "latest_alert_ta": alerts[0]["title_ta"] if alerts else None,
        "petrol_price": fuel_row.get("petrol_price") if fuel_row else None,
        "diesel_price": fuel_row.get("diesel_price") if fuel_row else None,
        "fuel_price_date": fuel_row.get("price_date") if fuel_row else None,
        "next_renewal_type": next_doc.get("doc_type") if next_doc else None,
        "next_renewal_date": next_doc.get("expiry_date") if next_doc else None,
    }


# --- Rule-Based Driving Risk Warnings (does NOT claim to predict accidents) ---
@router.get("/vehicles/{vehicle_id}/driving-risk")
def driving_risk(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    alerts = get_store().list_alerts(vehicle_id, limit=100)
    overspeed = sum(1 for a in alerts if a.get("type") == "overspeed")
    harsh_brake = sum(1 for a in alerts if a.get("type") == "harsh_braking")
    sudden_accel = sum(1 for a in alerts if a.get("type") == "sudden_accel")

    total_events = overspeed + harsh_brake + sudden_accel
    if total_events == 0:
        level = "low"
        message_en = "No overspeed or harsh-driving events recorded yet."
        message_ta = "அதிவேகம் அல்லது திடீர் பிரேக் நிகழ்வுகள் இதுவரை பதிவாகவில்லை."
    elif total_events <= 2:
        level = "moderate"
        message_en = "A few speed or braking alerts were recorded. Drive smoothly and stay within speed limits."
        message_ta = "சில வேக அல்லது பிரேக் எச்சரிக்கைகள் பதிவாகியுள்ளன. பாதுகாப்பான வேகத்தில் ஓட்டவும்."
    else:
        level = "elevated"
        message_en = "Multiple speed or braking alerts were recorded recently. Consider gentler braking and lower speed."
        message_ta = "பல வேக அல்லது பிரேக் எச்சரிக்கைகள் பதிவாகியுள்ளன. மெதுவான பிரேக் மற்றும் குறைந்த வேகத்தைக் கடைப்பிடிக்கவும்."

    return {
        "level": level,
        "overspeed_events": overspeed,
        "harsh_braking_events": harsh_brake,
        "sudden_accel_events": sudden_accel,
        "message_en": message_en,
        "message_ta": message_ta,
        "disclaimer_en": "Simple rule-based summary of recorded alerts. This does not predict accidents.",
        "disclaimer_ta": "பதிவான எச்சரிக்கைகளின் எளிய விதி-அடிப்படை சுருக்கம் மட்டுமே. இது விபத்துகளை முன்னறிவிக்காது.",
    }


# --- Vehicle Diagnostics (OBD/hardware only; never fake fault codes) ---
@router.get("/vehicles/{vehicle_id}/diagnostics")
def get_diagnostics(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    live = store.get_live_state(vehicle_id)
    rows = store.list_diagnostics(vehicle_id)
    return {
        "available": bool(rows),
        "battery_v": live.get("battery_v") if live else None,
        "fault_codes": rows,
        "note": None if rows else "Not available — requires compatible OBD/diagnostic hardware.",
    }


# --- Help FAQ & Support Tickets (NO 24/7 support promise) ---
@router.get("/support/faq")
def support_faq():
    return {
        "faqs": [
            {
                "q_en": "Why does speed or fuel level say Not available?",
                "a_en": "We never show fake data. Fuel level and fault codes need extra sensors or OBD hardware. Speed appears only when a fresh GPS fix arrives.",
                "q_ta": "வேகம் அல்லது எரிபொருள் அளவு 'கிடைக்கவில்லை' என ஏன் காட்டுகிறது?",
                "a_ta": "நாங்கள் போலித் தரவைக் காட்ட மாட்டோம். எரிபொருள் அளவு மற்றும் தவறு குறியீடுகளுக்கு தனி சென்சார் அல்லது OBD தேவை.",
            },
            {
                "q_en": "What can trusted family contacts see?",
                "a_en": "Only the alert message and the single location snapshot captured during that alert, after they accept your invite. Never live tracking or trip history.",
                "q_ta": "நம்பிக்கைக்குரிய குடும்பத்தினர் என்ன பார்க்கலாம்?",
                "a_ta": "அவர்கள் அழைப்பை ஏற்ற பிறகு, எச்சரிக்கை செய்தி மற்றும் அந்த எச்சரிக்கையின் இடத்தை மட்டுமே பார்க்கலாம். நேரடி கண்காணிப்பு அல்லது பயண வரலாறை பார்க்க முடியாது.",
            },
            {
                "q_en": "When will my support ticket get a reply?",
                "a_en": "Tickets are reviewed by our team during regular support hours. We do not offer 24/7 live support yet.",
                "q_ta": "எனது உதவி டிக்கெட்டுக்கு எப்போது பதில் கிடைக்கும்?",
                "a_ta": "எங்கள் குழு வழக்கமான பணி நேரத்தில் பதிலளிக்கும். 24/7 நேரடி சேவை தற்போது இல்லை.",
            },
        ]
    }


@router.get("/support/tickets")
def list_tickets(user: dict = Depends(get_current_user)):
    return {"tickets": get_store().list_support_tickets(user["id"])}


@router.post("/support/tickets", status_code=201)
def create_ticket(body: TicketCreate, user: dict = Depends(get_current_user)):
    check_rate_limit(f"ticket:{user['id']}", max_requests=5, window_seconds=300)
    if body.vehicle_id:
        require_vehicle_owner(body.vehicle_id, user["id"])
    return get_store().create_support_ticket(
        user["id"],
        {
            "vehicle_id": body.vehicle_id,
            "subject": body.subject.strip(),
            "message": body.message.strip(),
            "status": "open",
        },
    )


# --- GDPR/Privacy: Export My Data & Permanent Account Deletion ---
@router.get("/account/export")
def export_my_data(user: dict = Depends(get_current_user)):
    check_rate_limit(f"export:{user['id']}", max_requests=3, window_seconds=300)
    store = get_store()
    vehicles = store.list_vehicles_for_owner(user["id"])
    bundle = []
    for v in vehicles:
        vid = v["id"]
        bundle.append(
            {
                "vehicle": v,
                "trips": store.list_trips(vid, limit=200),
                "alerts": store.list_alerts(vid, limit=200),
                "geofences": store.list_geofences(vid),
                "fuel_logs": store.list_fuel_logs(vid),
                "documents": store.list_documents(vid),
                "maintenance": store.list_maintenance(vid),
            }
        )
    return {
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "date": date.today().isoformat(),
        "user_id": user["id"],
        "vehicles": bundle,
        "support_tickets": store.list_support_tickets(user["id"]),
    }


@router.delete("/account")
def delete_my_account(body: DeleteAccountRequest, user: dict = Depends(get_current_user)):
    check_rate_limit(f"delacct:{user['id']}", max_requests=3, window_seconds=300)
    if body.confirm_text.strip().upper() != "DELETE":
        raise HTTPException(status_code=400, detail="Type DELETE to permanently delete your account.")
    result = get_store().delete_user_account(user["id"])
    return {"status": "deleted", **result}
