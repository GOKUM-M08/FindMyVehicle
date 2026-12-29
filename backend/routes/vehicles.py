"""Vehicle CRUD and GPS tracker linking (IMEI + one-time activation code)."""

from __future__ import annotations

import re
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from auth import get_current_user, require_vehicle_owner
from store import get_store, verify_activation_code

router = APIRouter()

FuelType = Literal["petrol", "diesel", "cng", "ev", "other"]


class VehicleCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=60)
    reg_number: Optional[str] = Field(None, max_length=24)
    make_model: Optional[str] = Field(None, max_length=60)
    fuel_type: FuelType = "petrol"
    mileage_kmpl: Optional[float] = Field(None, gt=0, le=200)
    city: Optional[str] = Field(None, max_length=60)
    photo_url: Optional[str] = Field(None, max_length=400)


class VehicleUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=60)
    reg_number: Optional[str] = Field(None, max_length=24)
    make_model: Optional[str] = Field(None, max_length=60)
    fuel_type: Optional[FuelType] = None
    mileage_kmpl: Optional[float] = Field(None, gt=0, le=200)
    city: Optional[str] = Field(None, max_length=60)
    photo_url: Optional[str] = Field(None, max_length=400)


class LinkTrackerRequest(BaseModel):
    imei: str = Field(..., min_length=8, max_length=20)
    activation_code: str = Field(..., min_length=4, max_length=40)


def _clean_imei(raw: str) -> str:
    digits = re.sub(r"\s+", "", raw.strip())
    if not digits.isdigit() or not (8 <= len(digits) <= 20):
        raise HTTPException(
            status_code=400,
            detail="IMEI must contain 8 to 20 digits only.",
        )
    return digits


@router.get("/")
def list_my_vehicles(user: dict = Depends(get_current_user)):
    store = get_store()
    vehicles = store.list_vehicles_for_owner(user["id"])
    return {"vehicles": vehicles}


@router.post("/", status_code=201)
def create_vehicle(body: VehicleCreate, user: dict = Depends(get_current_user)):
    store = get_store()
    vehicle = store.create_vehicle(user["id"], body.model_dump())
    return vehicle


@router.get("/{vehicle_id}")
def get_vehicle(vehicle_id: str, user: dict = Depends(get_current_user)):
    return require_vehicle_owner(vehicle_id, user["id"])


@router.patch("/{vehicle_id}")
def update_vehicle(
    vehicle_id: str,
    body: VehicleUpdate,
    user: dict = Depends(get_current_user),
):
    require_vehicle_owner(vehicle_id, user["id"])
    patch = {k: v for k, v in body.model_dump().items() if v is not None}
    if not patch:
        raise HTTPException(status_code=400, detail="No fields provided to update.")
    updated = get_store().update_vehicle(vehicle_id, patch)
    return updated


@router.delete("/{vehicle_id}")
def delete_vehicle(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    get_store().delete_vehicle(vehicle_id)
    return {"status": "deleted", "vehicle_id": vehicle_id}


@router.post("/{vehicle_id}/link-tracker")
def link_tracker(
    vehicle_id: str,
    body: LinkTrackerRequest,
    user: dict = Depends(get_current_user),
):
    """Link a GPS tracker IMEI to this vehicle using proof of ownership.

    Rules:
    - Caller must own vehicle_id.
    - One IMEI can belong to only ONE account/vehicle.
    - Activation code must exist for that IMEI, match its hash, and be unused.
    """
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    imei = _clean_imei(body.imei)
    store = get_store()

    existing = store.get_vehicle_by_imei(imei)
    if existing and existing["id"] != vehicle_id:
        raise HTTPException(
            status_code=409,
            detail="This GPS tracker is already linked to another vehicle or account.",
        )
    if vehicle.get("imei") == imei:
        return {"status": "already_linked", "vehicle": vehicle}

    code_row = store.get_activation_code(imei)
    if not code_row:
        raise HTTPException(
            status_code=404,
            detail="No activation record found for this IMEI.",
        )
    if code_row.get("is_used"):
        raise HTTPException(
            status_code=409,
            detail="This activation code has already been used.",
        )
    if not verify_activation_code(body.activation_code, code_row["code_hash"]):
        raise HTTPException(
            status_code=403,
            detail="Invalid activation code for this GPS tracker.",
        )

    store.mark_activation_code_used(imei, user["id"])
    updated = store.update_vehicle(vehicle_id, {"imei": imei})
    return {"status": "linked", "vehicle": updated}


@router.delete("/{vehicle_id}/link-tracker")
def unlink_tracker(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    updated = get_store().update_vehicle(vehicle_id, {"imei": None})
    return {"status": "unlinked", "vehicle": updated}
