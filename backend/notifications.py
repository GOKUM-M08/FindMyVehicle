"""Firebase Cloud Messaging (FCM) sender for owner & accepted-contact tokens.

Delivers private car alerts directly to registered device tokens (never public
guessable topics). Safely skips sending when Firebase credentials are absent
(tracked in BLOCKERS.md B-04).
"""

from __future__ import annotations

import json
import os
from datetime import timedelta
from typing import Optional

from logging_utils import get_logger
from notification_messages import get_channel

_log = get_logger("notifications")
_firebase_app = None
_firebase_attempted = False


def _ensure_firebase():
    global _firebase_app, _firebase_attempted
    if _firebase_app is not None:
        return _firebase_app
    if _firebase_attempted:
        return None
    _firebase_attempted = True

    cred_path = os.getenv("FIREBASE_CREDENTIALS", "").strip()
    env_json = os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if not cred_path and not env_json:
        return None

    try:
        import firebase_admin  # type: ignore
        from firebase_admin import credentials  # type: ignore

        if cred_path and os.path.exists(cred_path):
            cred = credentials.Certificate(cred_path)
        elif env_json:
            cred = credentials.Certificate(json.loads(env_json))
        else:
            return None
        _firebase_app = firebase_admin.initialize_app(cred)
        _log.info("Firebase Admin initialized.")
        return _firebase_app
    except Exception as exc:
        _log.warning("Firebase disabled: %s", type(exc).__name__)
        return None


def send_token_alert(
    token: str,
    title: str,
    body: str,
    severity: str,
    lang: str,
    data: Optional[dict] = None,
) -> bool:
    """Send high-priority voice-channel-ready FCM notification to one device token."""
    app = _ensure_firebase()
    if app is None:
        return False

    try:
        from firebase_admin import messaging  # type: ignore

        channel_id, sound_name = get_channel(severity, lang)
        str_data = {str(k): str(v) for k, v in (data or {}).items() if v is not None}
        str_data["channel_id"] = channel_id

        msg = messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            android=messaging.AndroidConfig(
                priority="high",
                ttl=timedelta(minutes=10),
                notification=messaging.AndroidNotification(
                    channel_id=channel_id,
                    sound=sound_name,
                ),
            ),
            data=str_data,
            token=token,
        )
        messaging.send(msg)
        return True
    except Exception as exc:
        _log.warning("FCM send failed: %s", type(exc).__name__)
        return False
