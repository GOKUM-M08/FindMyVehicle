"""Car simulator for Find My Vehicle Phase 1 testing (no real car needed).

Sends realistic GPS points along a sample drive in Chennai directly to the
real POST /traccar-forward endpoint so you can verify live location, speed,
freshness, and trip history end-to-end.

Example:
  python scripts/simulate_vehicle.py --url http://127.0.0.1:8000 \
    --secret change-me --imei 860000000000001 --interval 2
"""

from __future__ import annotations

import argparse
import math
import sys
import time
from datetime import datetime, timezone

import httpx

# Short Chennai loop (T. Nagar -> Mount Road -> Saidapet)
SAMPLE_ROUTE: list[tuple[float, float]] = [
    (13.0418, 80.2341),
    (13.0426, 80.2368),
    (13.0435, 80.2397),
    (13.0442, 80.2428),
    (13.0431, 80.2462),
    (13.0407, 80.2484),
    (13.0378, 80.2496),
    (13.0349, 80.2482),
    (13.0332, 80.2450),
    (13.0325, 80.2414),
    (13.0338, 80.2376),
    (13.0365, 80.2351),
    (13.0394, 80.2339),
    (13.0418, 80.2341),
]


def _bearing_deg(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dl = math.radians(lon2 - lon1)
    y = math.sin(dl) * math.cos(p2)
    x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
    return round((math.degrees(math.atan2(y, x)) + 360) % 360, 1)


def simulate_drive(
    base_url: str,
    secret: str,
    imei: str,
    interval_sec: float = 2.0,
    speed_kmh: float = 34.0,
) -> list[dict]:
    results: list[dict] = []
    endpoint = f"{base_url.rstrip('/')}/traccar-forward"
    headers = {"X-Traccar-Secret": secret}

    with httpx.Client(timeout=10.0) as client:
        for idx, (lat, lon) in enumerate(SAMPLE_ROUTE):
            is_last = idx == len(SAMPLE_ROUTE) - 1
            nxt = SAMPLE_ROUTE[min(idx + 1, len(SAMPLE_ROUTE) - 1)]
            course = _bearing_deg(lat, lon, nxt[0], nxt[1]) if not is_last else 0.0
            payload = {
                "uniqueId": imei,
                "latitude": lat,
                "longitude": lon,
                "speed": 0.0 if is_last else speed_kmh,
                "speedUnit": "kmh",
                "course": course,
                "ignition": not is_last,
                "fixTime": datetime.now(timezone.utc).isoformat(),
            }
            resp = client.post(endpoint, json=payload, headers=headers)
            resp.raise_for_status()
            data = resp.json()
            results.append(data)
            print(f"[{idx + 1}/{len(SAMPLE_ROUTE)}] {lat:.4f},{lon:.4f} -> {data}")
            if not is_last and interval_sec > 0:
                time.sleep(interval_sec)

    return results


def main() -> None:
    parser = argparse.ArgumentParser(description="Simulate a GPS tracker drive.")
    parser.add_argument("--url", default="http://127.0.0.1:8000")
    parser.add_argument("--secret", required=True, help="TRACCAR_FORWARD_SECRET value")
    parser.add_argument("--imei", required=True, help="Linked vehicle IMEI")
    parser.add_argument("--interval", type=float, default=2.0)
    parser.add_argument("--speed", type=float, default=34.0)
    args = parser.parse_args()

    try:
        simulate_drive(args.url, args.secret, args.imei, args.interval, args.speed)
        print("Simulation complete.")
    except Exception as exc:
        print(f"Simulation failed: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
