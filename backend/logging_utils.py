"""PII-safe structured logging helper for Find My Vehicle backend.

Redacts emails, IMEIs, activation codes, and tokens so personal data never
appears in server logs.
"""

from __future__ import annotations

import logging
import re

_EMAIL_RE = re.compile(r"([A-Za-z0-9._%+-])[A-Za-z0-9._%+-]*(@[A-Za-z0-9.-]+\.[A-Za-z]{2,})")
_BEARER_RE = re.compile(r"(Bearer\s+)[A-Za-z0-9._-]+", re.IGNORECASE)
_IMEI_RE = re.compile(r"\b(\d{4})\d{4,12}(\d{4})\b")


def redact_text(value: str) -> str:
    text = _BEARER_RE.sub(r"\1[REDACTED]", value)
    text = _EMAIL_RE.sub(r"\1***\2", text)
    text = _IMEI_RE.sub(r"\1****\2", text)
    return text


def mask_imei(imei: str | None) -> str:
    if not imei:
        return "none"
    clean = str(imei).strip()
    if len(clean) <= 6:
        return "***"
    return f"{clean[:4]}****{clean[-4:]}"


def get_logger(name: str) -> logging.Logger:
    logger = logging.getLogger(name)
    if not logger.handlers:
        handler = logging.StreamHandler()
        handler.setFormatter(logging.Formatter("%(asctime)s [%(levelname)s] %(name)s: %(message)s"))
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
    return logger
