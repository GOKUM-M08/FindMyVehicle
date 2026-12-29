"""Single swappable daily fuel price provider module (India, NO scraping).

Change the provider in ONE place by implementing `fetch_city_fuel_price(city)`
and setting `FUEL_PRICE_PROVIDER` + `FUEL_PRICE_API_KEY` in backend/.env.
See docs/fuel_price_api_comparison.md for options.

Never invents or hardcodes fake prices: returns None when unconfigured or failed
so the backend serves the last saved DB price with its exact `price_date`.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from datetime import date
from typing import Optional

import httpx

from logging_utils import get_logger

_log = get_logger("fuel_price_provider")


@dataclass(frozen=True)
class FuelPriceQuote:
    city: str
    petrol_price: Optional[float]
    diesel_price: Optional[float]
    price_date: str
    provider: str


def fetch_city_fuel_price(city: str) -> Optional[FuelPriceQuote]:
    provider = os.getenv("FUEL_PRICE_PROVIDER", "").strip().lower()
    api_key = os.getenv("FUEL_PRICE_API_KEY", "").strip()
    api_host = os.getenv("FUEL_PRICE_API_HOST", "").strip()
    api_url = os.getenv("FUEL_PRICE_API_URL", "").strip()

    if not provider or not api_key:
        _log.info("Fuel price provider not configured (see BLOCKERS.md B-05).")
        return None

    if provider == "rapidapi" and api_url and api_host:
        try:
            with httpx.Client(timeout=10.0) as client:
                resp = client.get(
                    api_url,
                    params={"city": city.strip()},
                    headers={"X-RapidAPI-Key": api_key, "X-RapidAPI-Host": api_host},
                )
                resp.raise_for_status()
                body = resp.json()
            petrol = _extract_float(body, ("petrol", "petrol_price", "Petrol"))
            diesel = _extract_float(body, ("diesel", "diesel_price", "Diesel"))
            if petrol is None and diesel is None:
                return None
            return FuelPriceQuote(
                city=city.strip(),
                petrol_price=petrol,
                diesel_price=diesel,
                price_date=str(body.get("date") or date.today().isoformat()),
                provider="rapidapi",
            )
        except Exception as exc:
            _log.warning("Fuel price fetch failed for provider=rapidapi: %s", type(exc).__name__)
            return None

    _log.warning("Unsupported FUEL_PRICE_PROVIDER=%s", provider)
    return None


def _extract_float(data: dict, keys: tuple[str, ...]) -> Optional[float]:
    if not isinstance(data, dict):
        return None
    for k in keys:
        val = data.get(k)
        if val is not None:
            try:
                num = float(str(val).replace("₹", "").strip())
                return round(num, 2) if num > 0 else None
            except (TypeError, ValueError):
                continue
    return None
