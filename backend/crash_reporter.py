"""Crash reporting adapter (Sentry/external DSN ready, zero fake DSN).

When SENTRY_DSN is set and sentry-sdk is installed, reports exceptions without
personal data. Otherwise logs redacted exception class + message safely.
"""

from __future__ import annotations

import os
from logging_utils import get_logger, redact_text

_log = get_logger("crash_reporter")
_sentry_enabled = False


def init_crash_reporting() -> bool:
    global _sentry_enabled
    dsn = os.getenv("SENTRY_DSN", "").strip()
    if not dsn:
        return False
    try:
        import sentry_sdk  # type: ignore

        sentry_sdk.init(dsn=dsn, send_default_pii=False, traces_sample_rate=0.05)
        _sentry_enabled = True
        _log.info("Crash reporting initialized (PII disabled).")
        return True
    except Exception as exc:
        _log.warning("Crash reporting unavailable: %s", redact_text(str(exc)))
        return False


def capture_exception(exc: Exception, context: str = "") -> None:
    safe_ctx = redact_text(context)
    safe_msg = redact_text(f"{type(exc).__name__}: {exc}")
    _log.error("Unhandled error [%s]: %s", safe_ctx, safe_msg)
    if _sentry_enabled:
        try:
            import sentry_sdk  # type: ignore

            sentry_sdk.capture_exception(exc)
        except Exception:
            pass
