"""Environment configuration for Find My Vehicle backend.

No secrets are hardcoded here — all sensitive values come from environment
variables or a local, gitignored backend/.env file.
"""

import os
from dotenv import load_dotenv

load_dotenv()


def _bool_env(name: str, default: bool = False) -> bool:
    return os.getenv(name, str(default)).strip().lower() in ("1", "true", "yes")


SUPABASE_URL: str = os.getenv("SUPABASE_URL", "").strip()
SUPABASE_SERVICE_ROLE_KEY: str = os.getenv("SUPABASE_SERVICE_ROLE_KEY", "").strip()

JWKS_CACHE_TTL_SECONDS: int = int(os.getenv("JWKS_CACHE_TTL_SECONDS", "600"))
JWKS_HTTP_TIMEOUT_SECONDS: float = float(os.getenv("JWKS_HTTP_TIMEOUT_SECONDS", "8.0"))

UPSTASH_REDIS_HOST: str = os.getenv("UPSTASH_REDIS_HOST", "").strip()
UPSTASH_REDIS_PORT: int = int(os.getenv("UPSTASH_REDIS_PORT", "6379"))
UPSTASH_REDIS_TOKEN: str = os.getenv("UPSTASH_REDIS_TOKEN", "").strip()

TRACCAR_FORWARD_SECRET: str = os.getenv("TRACCAR_FORWARD_SECRET", "").strip()
TRACKER_REPLY_SECRET: str = os.getenv("TRACKER_REPLY_SECRET", "").strip()
CORS_ORIGINS: list[str] = [
    o.strip()
    for o in os.getenv("CORS_ORIGINS", "*").split(",")
    if o.strip()
]

# Strictly for automated tests & local car-simulator trials without a live DB.
ALLOW_LOCAL_TEST_STORE: bool = _bool_env("ALLOW_LOCAL_TEST_STORE", False)
LOCAL_TEST_AUTH_SECRET: str = os.getenv("LOCAL_TEST_AUTH_SECRET", "").strip()

LIVE_WINDOW_SECONDS: int = 60
CLOCK_SKEW_SECONDS: int = 30
TRIP_IDLE_END_SECONDS: int = 300  # 5 min stopped closes an active trip
MOVING_SPEED_THRESHOLD_KMH: float = 2.0
