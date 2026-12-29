"""Lightweight sliding-window rate limiter for sensitive API endpoints."""

from __future__ import annotations

import threading
import time
from collections import defaultdict

from fastapi import HTTPException

_lock = threading.Lock()
_hits: dict[str, list[float]] = defaultdict(list)


def reset_rate_limits() -> None:
    with _lock:
        _hits.clear()


def check_rate_limit(key: str, max_requests: int, window_seconds: int = 60) -> None:
    """Raise HTTP 429 if `key` exceeds `max_requests` within `window_seconds`."""
    now = time.monotonic()
    cutoff = now - window_seconds
    with _lock:
        recent = [ts for ts in _hits[key] if ts > cutoff]
        if len(recent) >= max_requests:
            _hits[key] = recent
            raise HTTPException(
                status_code=429,
                detail="Too many requests. Please wait a moment and try again.",
            )
        recent.append(now)
        _hits[key] = recent
