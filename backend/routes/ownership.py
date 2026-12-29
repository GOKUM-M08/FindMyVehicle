"""Phase 3 API routes: fuel prices, trip fuel estimates, fill-up logs, docs & maintenance."""

from __future__ import annotations

from datetime import date
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from auth import get_current_user, require_vehicle_owner
from store import get_store

router = APIRouter()


class FuelLogCreate(BaseModel):
    fuel_type: Literal["petrol", "diesel", "cng", "ev"] = "petrol"
    litres: float = Field(..., gt=0, le=500)
    price_per_litre: float = Field(..., gt=0, le=1000)
    odometer_km: Optional[float] = Field(None, ge=0, le=2000000)
    full_tank: bool = False
    notes: Optional[str] = Field(None, max_length=200)


class DocumentCreate(BaseModel):
    doc_type: Literal["insurance", "puc", "rc", "fc", "other"]
    doc_number: Optional[str] = Field(None, max_length=60)
    expiry_date: date
    remind_days_before: int = Field(30, ge=1, le=180)
    notes: Optional[str] = Field(None, max_length=200)


class MaintenanceCreate(BaseModel):
    category: Literal["service", "oil", "tyres", "battery", "custom"]
    title: str = Field(..., min_length=1, max_length=80)
    due_date: Optional[date] = None
    due_odometer_km: Optional[float] = Field(None, ge=0, le=2000000)
    remind_days_before: int = Field(14, ge=1, le=180)
    notes: Optional[str] = Field(None, max_length=200)


class MaintenanceUpdate(BaseModel):
    is_done: Optional[bool] = None
    title: Optional[str] = Field(None, min_length=1, max_length=80)
    due_date: Optional[date] = None


def _doc_status(expiry_str: str, remind_days: int) -> tuple[int, str]:
    try:
        exp = date.fromisoformat(str(expiry_str)[:10])
    except Exception:
        return 0, "unknown"
    days_left = (exp - date.today()).days
    if days_left < 0:
        return days_left, "expired"
    if days_left <= remind_days:
        return days_left, "due_soon"
    return days_left, "valid"


def _fuel_price_for_vehicle(store, vehicle: dict) -> tuple[Optional[float], Optional[dict]]:
    city = (vehicle.get("city") or "").strip()
    if not city:
        return None, None
    row = store.get_latest_fuel_price(city)
    if not row:
        return None, None
    ft = str(vehicle.get("fuel_type") or "petrol").lower()
    if ft == "diesel":
        return row.get("diesel_price"), row
    if ft == "petrol":
        return row.get("petrol_price"), row
    return None, row


@router.get("/vehicles/{vehicle_id}/fuel-price")
def get_vehicle_fuel_price(vehicle_id: str, user: dict = Depends(get_current_user)):
    """Read daily fuel price saved by the backend (never fetched by the app)."""
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    price, row = _fuel_price_for_vehicle(get_store(), vehicle)
    if not row:
        return {
            "available": False,
            "city": vehicle.get("city"),
            "petrol_price": None,
            "diesel_price": None,
            "price_date": None,
            "is_stale": False,
        }
    is_stale = str(row.get("price_date")) != date.today().isoformat()
    return {
        "available": True,
        "city": row.get("city"),
        "petrol_price": row.get("petrol_price"),
        "diesel_price": row.get("diesel_price"),
        "vehicle_fuel_price": price,
        "price_date": row.get("price_date"),
        "provider": row.get("provider"),
        "is_stale": is_stale,
    }


@router.get("/vehicles/{vehicle_id}/fuel-estimate")
def estimate_trips_fuel_cost(vehicle_id: str, user: dict = Depends(get_current_user)):
    """Estimate fuel cost = distance / mileage * saved price (clearly labelled Estimate)."""
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    mileage = vehicle.get("mileage_kmpl")
    price, row = _fuel_price_for_vehicle(store, vehicle)
    trips = store.list_trips(vehicle_id, limit=100)
    today_prefix = date.today().isoformat()
    today_km = sum(float(t.get("distance_km") or 0.0) for t in trips if str(t.get("started_at", "")).startswith(today_prefix))

    if not mileage or not price:
        return {
            "label": "Estimate",
            "available": False,
            "today_distance_km": round(today_km, 2),
            "today_estimate_inr": None,
            "mileage_kmpl": mileage,
            "fuel_price": price,
            "price_date": row.get("price_date") if row else None,
        }

    estimate = round((today_km / float(mileage)) * float(price), 2)
    return {
        "label": "Estimate",
        "available": True,
        "today_distance_km": round(today_km, 2),
        "today_estimate_inr": estimate,
        "mileage_kmpl": float(mileage),
        "fuel_price": float(price),
        "price_date": row.get("price_date"),
    }


# --- Actual Owner Fuel Logs (Creative extra feature) ---
@router.get("/vehicles/{vehicle_id}/fuel-logs")
def list_fuel_logs(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    logs = get_store().list_fuel_logs(vehicle_id)
    total_spent = round(sum(float(l.get("total_cost") or 0) for l in logs), 2)
    total_litres = round(sum(float(l.get("litres") or 0) for l in logs), 2)
    return {"logs": logs, "total_spent": total_spent, "total_litres": total_litres}


@router.post("/vehicles/{vehicle_id}/fuel-logs", status_code=201)
def create_fuel_log(vehicle_id: str, body: FuelLogCreate, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    total_cost = round(body.litres * body.price_per_litre, 2)
    return get_store().create_fuel_log(
        vehicle_id,
        {
            **body.model_dump(),
            "total_cost": total_cost,
        },
    )


@router.delete("/vehicles/{vehicle_id}/fuel-logs/{log_id}")
def delete_fuel_log(vehicle_id: str, log_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    if not get_store().delete_fuel_log(vehicle_id, log_id):
        raise HTTPException(status_code=404, detail="Fuel log not found.")
    return {"status": "deleted"}


# --- Vehicle Documents (RC, FC, Insurance, PUC) ---
@router.get("/vehicles/{vehicle_id}/documents")
def list_documents(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    docs = get_store().list_documents(vehicle_id)
    enriched = []
    for d in docs:
        days_left, status = _doc_status(str(d["expiry_date"]), int(d.get("remind_days_before", 30)))
        enriched.append({**d, "days_left": days_left, "status": status})
    next_renewal = enriched[0] if enriched else None
    return {"documents": enriched, "next_renewal": next_renewal}


@router.post("/vehicles/{vehicle_id}/documents", status_code=201)
def create_document(vehicle_id: str, body: DocumentCreate, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    payload = {**body.model_dump(), "expiry_date": body.expiry_date.isoformat()}
    created = get_store().create_document(vehicle_id, payload)
    days_left, status = _doc_status(str(created["expiry_date"]), int(created.get("remind_days_before", 30)))
    return {**created, "days_left": days_left, "status": status}


@router.delete("/vehicles/{vehicle_id}/documents/{doc_id}")
def delete_document(vehicle_id: str, doc_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    if not get_store().delete_document(vehicle_id, doc_id):
        raise HTTPException(status_code=404, detail="Document not found.")
    return {"status": "deleted"}


# --- Maintenance Reminders (Service, Oil, Tyres, Custom) ---
@router.get("/vehicles/{vehicle_id}/maintenance")
def list_maintenance(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    return {"reminders": get_store().list_maintenance(vehicle_id)}


@router.post("/vehicles/{vehicle_id}/maintenance", status_code=201)
def create_maintenance(vehicle_id: str, body: MaintenanceCreate, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    payload = body.model_dump()
    if payload.get("due_date") is not None:
        payload["due_date"] = payload["due_date"].isoformat()
    return get_store().create_maintenance(vehicle_id, payload)


@router.patch("/vehicles/{vehicle_id}/maintenance/{rem_id}")
def update_maintenance(
    vehicle_id: str,
    rem_id: str,
    body: MaintenanceUpdate,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    patch = {k: v for k, v in body.model_dump().items() if v is not None}
    if "due_date" in patch:
        patch["due_date"] = patch["due_date"].isoformat()
    updated = get_store().update_maintenance(vehicle_id, rem_id, patch)
    if not updated:
        raise HTTPException(status_code=404, detail="Reminder not found.")
    return updated


@router.delete("/vehicles/{vehicle_id}/maintenance/{rem_id}")
def delete_maintenance(vehicle_id: str, rem_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    if not get_store().delete_maintenance(vehicle_id, rem_id):
        raise HTTPException(status_code=404, detail="Reminder not found.")
    return {"status": "deleted"}
