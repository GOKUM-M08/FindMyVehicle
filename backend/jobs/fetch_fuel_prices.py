"""Daily scheduled job to fetch petrol & diesel prices per vehicle city.

Run once a day (cron / Render Cron Job / GitHub Actions):
  python jobs/fetch_fuel_prices.py
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from fuel_price_provider import fetch_city_fuel_price  # noqa: E402
from logging_utils import get_logger  # noqa: E402
from store import get_store  # noqa: E402

_log = get_logger("fetch_fuel_prices")


def run_daily_fetch() -> dict[str, int]:
    store = get_store()
    cities = store.list_distinct_cities()
    saved = 0
    skipped = 0
    for city in cities:
        quote = fetch_city_fuel_price(city)
        if quote is None:
            skipped += 1
            continue
        store.save_fuel_price(
            {
                "city": quote.city,
                "petrol_price": quote.petrol_price,
                "diesel_price": quote.diesel_price,
                "price_date": quote.price_date,
                "provider": quote.provider,
            }
        )
        saved += 1
    _log.info("Fuel price job finished: saved=%d skipped=%d", saved, skipped)
    return {"saved": saved, "skipped": skipped}


if __name__ == "__main__":
    run_daily_fetch()
