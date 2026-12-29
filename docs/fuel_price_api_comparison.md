# Daily Fuel Price API Options for India (No Scraping)

To fetch daily petrol & diesel prices automatically by city without scraping websites:

| Provider | Coverage & Method | Typical Free Tier | Paid Pricing | Reliability / Notes |
|---|---|---|---|---|
| **RapidAPI — Daily Fuel Prices India** (third-party aggregators) | REST API by city/state (petrol & diesel) | ~50–100 requests/month on basic free plans | ~\$5–\$15/month depending on vendor | Good for single-city daily cron (1 call/city/day = ~30 calls/month); verify vendor SLA & data freshness before upgrading. |
| **API Setu / Open Government Data (data.gov.in)** | Official Indian government portals | Free with registration | Free | Authoritative, but city-level daily retail fuel feeds can lag or vary in availability/schema. |
| **Custom Distributor / Commercial Telematics Feed** | Licensed commercial feed (e.g., IOCL/BPCL partner) | Usually none | Custom contract | Highest reliability for large customer bases; worth evaluating at scale. |

### How Our Code Handles This
- All provider logic lives in **one swappable file**: `backend/fuel_price_provider.py`.
- A daily job (`backend/jobs/fetch_fuel_prices.py`) calls the provider **once per city per day** and stores the result in `public.fuel_prices`.
- The Flutter app **only** reads from our backend — never from the third-party API directly.
- If no API key is configured **or** a daily fetch fails, the API returns the **last saved price with its exact `price_date`** (or `null` / `"Not available"` if none was ever saved). Never fakes a price.

**Action needed (tracked in `BLOCKERS.md` B-05):** Choose a provider, sign up for an API key, and set `FUEL_PRICE_PROVIDER` and `FUEL_PRICE_API_KEY` in `backend/.env`.
