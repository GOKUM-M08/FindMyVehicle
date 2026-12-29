"""Redis live cache and WebSocket broadcast manager (reused pattern)."""

import json
import time
from typing import Any, Dict, List
from database import redis_client

active_connections: Dict[str, List[Any]] = {}


def register_connection(vehicle_id: str, websocket: Any) -> None:
    active_connections.setdefault(vehicle_id, []).append(websocket)


def remove_connection(vehicle_id: str, websocket: Any) -> None:
    conns = active_connections.get(vehicle_id)
    if conns and websocket in conns:
        conns.remove(websocket)


def cache_vehicle_position(vehicle_id: str, state: dict) -> None:
    """Cache latest vehicle state in Redis with exact speed (no bus clamps)."""
    try:
        mapping = {
            "latitude": state.get("latitude"),
            "longitude": state.get("longitude"),
            "speed_kmh": state.get("speed_kmh", 0.0),
            "course": state.get("course"),
            "ignition": "" if state.get("ignition") is None else str(bool(state["ignition"])).lower(),
            "status": state.get("status", "offline"),
            "fix_time": state.get("fix_time", ""),
            "updated_at": str(int(time.time())),
        }
        redis_client.hset(f"vehicle:{vehicle_id}", mapping=mapping)
        redis_client.expire(f"vehicle:{vehicle_id}", 10800)
    except Exception as exc:
        print(f"[broadcast] Redis cache write failed: {exc}")


async def broadcast_vehicle_position(vehicle_id: str, payload: dict) -> None:
    conns = list(active_connections.get(vehicle_id, []))
    if not conns:
        return
    message = json.dumps(payload)
    dead: list[Any] = []
    for ws in conns:
        try:
            await ws.send_text(message)
        except Exception:
            dead.append(ws)
    for ws in dead:
        remove_connection(vehicle_id, ws)
