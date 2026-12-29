"""Bilingual (Tamil & English) alert templates and versioned Android channels.

Reused pattern from Find My Bus notifications, rewritten for car owners.
"""

from __future__ import annotations

SUPPORTED_LANGUAGES = ("en", "ta")

CHANNELS = {
    "critical": {"en": ("fmv_critical_en_v1", "fmv_alert_critical"), "ta": ("fmv_critical_ta_v1", "fmv_alert_critical")},
    "warning": {"en": ("fmv_warning_en_v1", "fmv_alert_warning"), "ta": ("fmv_warning_ta_v1", "fmv_alert_warning")},
    "info": {"en": ("fmv_info_en_v1", "fmv_alert_info"), "ta": ("fmv_info_ta_v1", "fmv_alert_info")},
}

TEMPLATES = {
    "geofence_enter": (
        "Entered safe zone",
        "பாதுகாப்பு எல்லைக்குள் வந்தது",
        "{vehicle} entered {zone}.",
        "{vehicle} {zone} எல்லைக்குள் நுழைந்தது.",
    ),
    "geofence_exit": (
        "Left safe zone",
        "பாதுகாப்பு எல்லையை விட்டு சென்றது",
        "{vehicle} left {zone}.",
        "{vehicle} {zone} எல்லையை விட்டு வெளியேறியது.",
    ),
    "theft": (
        "Unexpected movement",
        "எதிர்பாராத நகர்வு எச்சரிக்கை",
        "{vehicle} moved while ignition was off ({speed} km/h).",
        "எஞ்சின் ஆஃப் நிலையில் {vehicle} நகர்ந்தது ({speed} கிமீ/ம).",
    ),
    "night_guard": (
        "Night-Guard alert",
        "இரவு காவல் எச்சரிக்கை",
        "{vehicle} moved during your Night-Guard window ({speed} km/h).",
        "உங்கள் இரவு காவல் நேரத்தில் {vehicle} நகர்ந்தது ({speed} கிமீ/ம).",
    ),
    "tamper": (
        "Power disconnected",
        "டிராக்கர் மின் துண்டிப்பு",
        "GPS tracker on {vehicle} reported external power disconnected.",
        "{vehicle} GPS டிராக்கரில் வெளிப்புற மின்சாரம் துண்டிக்கப்பட்டது.",
    ),
    "overspeed": (
        "Overspeed alert",
        "அதிவேக எச்சரிக்கை",
        "{vehicle} reached {speed} km/h (limit {limit} km/h).",
        "{vehicle} {speed} கிமீ/ம வேகத்தை எட்டியது (வரம்பு {limit} கிமீ/ம).",
    ),
    "harsh_braking": (
        "Harsh braking detected",
        "திடீர் பிரேக் கண்டறியப்பட்டது",
        "Estimated from GPS speed drop on {vehicle} ({delta} km/h/s).",
        "{vehicle} GPS வேகக் குறைவால் திடீர் பிரேக் மதிப்பிடப்பட்டது ({delta} கிமீ/ம/வி).",
    ),
    "sudden_accel": (
        "Sudden acceleration detected",
        "திடீர் வேக உயர்வு கண்டறியப்பட்டது",
        "Estimated from GPS speed jump on {vehicle} (+{delta} km/h/s).",
        "{vehicle} GPS வேக உயர்வால் திடீர் வேக உயர்வு மதிப்பிடப்பட்டது (+{delta} கிமீ/ம/வி).",
    ),
}


def build_alert_text(event_type: str, vars_dict: dict) -> tuple[str, str, str, str]:
    tpl = TEMPLATES.get(
        event_type,
        ("Vehicle alert", "வாகன எச்சரிக்கை", "Alert for {vehicle}.", "{vehicle} எச்சரிக்கை."),
    )
    safe = {
        "vehicle": str(vars_dict.get("vehicle") or "Your car"),
        "zone": str(vars_dict.get("zone") or "safe zone"),
        "speed": str(vars_dict.get("speed") or 0),
        "limit": str(vars_dict.get("limit") or 80),
        "delta": str(vars_dict.get("delta") or 0),
    }
    return (
        tpl[0],
        tpl[1],
        tpl[2].format(**safe),
        tpl[3].format(**safe),
    )


def get_channel(severity: str, lang: str) -> tuple[str, str]:
    lang_key = lang if lang in SUPPORTED_LANGUAGES else "en"
    return CHANNELS.get(severity, CHANNELS["warning"]).get(lang_key, ("fmv_warning_en_v1", "fmv_alert_warning"))
