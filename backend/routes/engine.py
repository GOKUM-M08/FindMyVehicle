"""Phase 5 API routes: safety-interlocked remote engine cut-off / restore."""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from auth import get_current_user, require_vehicle_owner
from rate_limit import check_rate_limit
from services.engine_control import (
    is_engine_cutoff_enabled,
    is_simulation_mode,
    record_tracker_reply,
    request_engine_action,
)
from store import get_store

router = APIRouter()


class EngineActionRequest(BaseModel):
    confirmed: bool = False
    password_reverified: bool = False


class TrackerReplyRequest(BaseModel):
    reply_text: str = Field(..., min_length=1, max_length=200)
    succeeded: bool = True


@router.get("/vehicles/{vehicle_id}/engine/status")
def engine_status(vehicle_id: str, user: dict = Depends(get_current_user)):
    require_vehicle_owner(vehicle_id, user["id"])
    return {
        "enabled": is_engine_cutoff_enabled(),
        "simulation": is_simulation_mode(),
        "commands": get_store().list_engine_commands(vehicle_id),
    }


@router.post("/vehicles/{vehicle_id}/engine/cutoff")
def engine_cutoff(
    vehicle_id: str,
    body: EngineActionRequest,
    user: dict = Depends(get_current_user),
):
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    check_rate_limit(f"engine:{user['id']}", max_requests=5, window_seconds=60)
    cmd = request_engine_action(
        store=get_store(),
        vehicle=vehicle,
        user_id=user["id"],
        action="cutoff",
        confirmed=body.confirmed,
        password_reverified=body.password_reverified,
    )
    if cmd["status"] == "refused":
        raise HTTPException(status_code=409, detail=cmd["refusal_reason"])
    return cmd


@router.post("/vehicles/{vehicle_id}/engine/restore")
def engine_restore(
    vehicle_id: str,
    body: EngineActionRequest,
    user: dict = Depends(get_current_user),
):
    vehicle = require_vehicle_owner(vehicle_id, user["id"])
    check_rate_limit(f"engine:{user['id']}", max_requests=5, window_seconds=60)
    cmd = request_engine_action(
        store=get_store(),
        vehicle=vehicle,
        user_id=user["id"],
        action="restore",
        confirmed=body.confirmed,
        password_reverified=body.password_reverified,
    )
    if cmd["status"] == "refused":
        raise HTTPException(status_code=409, detail=cmd["refusal_reason"])
    return cmd


@router.post("/vehicles/{vehicle_id}/engine/commands/{command_id}/reply")
def engine_tracker_reply(
    vehicle_id: str,
    command_id: str,
    body: TrackerReplyRequest,
    user: dict = Depends(get_current_user),
):
    """Records explicit GPS tracker confirmation reply (required before 'done')."""
    require_vehicle_owner(vehicle_id, user["id"])
    store = get_store()
    cmd = store.get_engine_command(command_id)
    if not cmd or cmd["vehicle_id"] != vehicle_id:
        raise HTTPException(status_code=404, detail="Command not found.")
    updated = record_tracker_reply(store, command_id, body.reply_text, body.succeeded)
    return updated
