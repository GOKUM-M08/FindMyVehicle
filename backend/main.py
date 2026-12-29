"""Find My Vehicle — Production FastAPI Backend (Phases 1–5)."""

import asyncio
import json

from fastapi import FastAPI, HTTPException, Request, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

import config
from auth import decode_user_token, require_vehicle_owner
from crash_reporter import capture_exception, init_crash_reporting
from routes import engine, ownership, safety, smart, tracking, vehicles
from services.broadcast import register_connection, remove_connection
from traccar_forward import router as traccar_router

init_crash_reporting()

app = FastAPI(title="Find My Vehicle API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=config.CORS_ORIGINS or ["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(Exception)
async def global_safe_exception_handler(request: Request, exc: Exception):
    """Never leak stack traces, internal SQL errors, or secrets to clients."""
    capture_exception(exc, context=f"{request.method} {request.url.path}")
    return JSONResponse(
        status_code=500,
        content={"detail": "An unexpected server error occurred. Please try again later."},
    )


app.include_router(vehicles.router, prefix="/api/vehicles", tags=["Vehicles"])
app.include_router(tracking.router, prefix="/api/vehicles", tags=["Tracking"])
app.include_router(safety.router, prefix="/api", tags=["Safety"])
app.include_router(ownership.router, prefix="/api", tags=["Ownership"])
app.include_router(smart.router, prefix="/api", tags=["Smart & Support"])
app.include_router(engine.router, prefix="/api", tags=["Engine Control"])
app.include_router(traccar_router, tags=["Traccar Forward"])


@app.get("/")
def root():
    return {"service": "Find My Vehicle API", "version": "1.0.0", "status": "ok"}


@app.get("/health")
def health():
    return {
        "status": "ok",
        "mode": "local_test" if config.ALLOW_LOCAL_TEST_STORE and not config.SUPABASE_URL else "supabase",
    }


@app.websocket("/ws/track/{vehicle_id}")
async def websocket_track(websocket: WebSocket, vehicle_id: str):
    """Owner-only live GPS stream: /ws/track/{vehicle_id}?token=<jwt>."""
    token = websocket.query_params.get("token", "").strip()
    try:
        user = decode_user_token(token)
        require_vehicle_owner(vehicle_id, user["id"])
    except HTTPException:
        await websocket.close(code=4401)
        return

    await websocket.accept()
    register_connection(vehicle_id, websocket)
    try:
        while True:
            await asyncio.sleep(25)
            await websocket.send_text(json.dumps({"type": "ping"}))
    except WebSocketDisconnect:
        remove_connection(vehicle_id, websocket)
    except Exception:
        remove_connection(vehicle_id, websocket)


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
