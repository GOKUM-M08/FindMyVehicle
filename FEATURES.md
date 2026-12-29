# Find My Vehicle — Production Feature Checklist & Test Report

Last updated: 2026-12-29  
Design: **Aurora Slate** (`flutter_map` + OpenStreetMap, portrait Android 360–430dp, 5 bottom tabs: Home, Trips, Safety, Vehicle, Profile; Voice button opens Assistant).

> **Status Legend**
> - `Passed on real device` — tested on a physical Android phone with real car/tracker
> - `Passed in simulation only` — automated backend/Flutter tests and/or car simulator passed
> - `Failed` — test failed
> - `Blocked (needs hardware/key)` — waiting on key, payment, JDK 17, keystore, live DB, or real hardware (see [BLOCKERS.md](BLOCKERS.md))

---

## Production Foundation & Security

| ID | Item | Status | Evidence |
|---|---|---|---|
| SEC-01 | Row Level Security (RLS) on every Supabase table (Phases 1–5) | Passed in simulation only | `database/schema.sql` + 4 additive migrations in `database/migrations/` (apply to live DB: B-03) |
| SEC-02 | Asymmetric Supabase JWKS JWT verification (no shared secret) | Passed in simulation only | `backend/tests/test_auth_jwks.py` (8/8 passed) |
| SEC-03 | Strict car ownership check on every API route + WebSocket | Passed in simulation only | `test_cross_user_isolation`, Phase 2–5 403 checks |
| SEC-04 | Input validation (Pydantic + Dart inline) & rate limits (HTTP 429) | Passed in simulation only | Verified in `test_phase5_engine_safety_interlocks` & widget tests |
| SEC-05 | Global safe error handler & PII-redacting logger | Passed in simulation only | `test_pii_redaction_helper` + `backend/main.py` |
| SEC-06 | HTTPS-only release builds (cleartext allowed ONLY in debug) | Passed in simulation only | `network_security_config.xml` (debug vs main) + `ApiClient` release guard |
| SEC-07 | Crash reporting adapter (zero fake DSN) | Blocked (needs hardware/key) | `SENTRY_DSN` needed (`BLOCKERS.md` B-06) |
| SEC-08 | Account deletion (`DELETE /api/account`) & data export (`/api/account/export`) | Passed in simulation only | `test_phase4_assistant_risk_diagnostics_support_export_delete` |
| SEC-09 | Privacy policy draft + backup plan | Passed in simulation only | `docs/privacy_policy.md` & `database/backup_plan.md` |
| SEC-10 | Signed release build configuration | Blocked (needs hardware/key) | `android/key.properties` & JDK 17 needed (`BLOCKERS.md` B-01, B-02) |
| SEC-11 | `_history.isNotEmpty` crash fix + safe modal pop + double-tap lock | Passed in simulation only | `safePop` & `Adding a car & linking GPS tracker` widget tests passed |

---

## Phase 1 — Core Tracking

| ID | Feature | Status | Evidence |
|---|---|---|---|
| P1-01 | Email & password Auth (Supabase) | Passed in simulation only | `AuthScreen` + JWKS backend tests (live project: B-03) |
| P1-02 | Multi-car CRUD (add, edit, delete, select active) | Passed in simulation only | `test_phase1.py` + `widget_test.dart` |
| P1-03 | Link GPS tracker by IMEI + one-time activation code (1 tracker = 1 account) | Passed in simulation only | Wrong code 403, duplicate IMEI 409 tested |
| P1-04 | Interactive live map (`flutter_map` + OpenStreetMap, dark tile filter) | Passed in simulation only | Upgraded from Google Maps; zero paid key required |
| P1-05 | Live speed, status (`Moving/Idle/Parked/Offline`), freshness check | Passed in simulation only | `isLiveTimestamp` Python + Dart unit tests |
| P1-06 | Trip history with route polyline, distance, duration, avg/max speed | Passed in simulation only | `test_phase1.py` + simulator (`4.68 km`, 14 points) |
| P1-07 | Authenticated Traccar forward ingest (shared secret, knots→km/h) | Blocked (needs hardware/key) | Code passed simulation; real relay pending (`BLOCKERS.md` B-07) |

---

## Phase 2 — Safety & Trusted Family Contacts

| ID | Feature | Status | Evidence |
|---|---|---|---|
| P2-01 | Geofences CRUD + interactive `flutter_map` circle picker | Passed in simulation only | `test_phase2_...` + `SafetyScreen` |
| P2-02 | Geofence entry & exit alerts | Passed in simulation only | `test_phase2_...` |
| P2-03 | Unexpected movement (theft) alert when ignition OFF | Passed in simulation only | `test_phase2_...` |
| P2-04 | Night-Guard curfew window alert (11 PM – 5 AM IST) *(extra feature)* | Passed in simulation only | `backend/services/safety.py` + `SafetyScreen` Rules |
| P2-05 | Tamper / power-cut alert *(fires only if tracker sends flag)* | Blocked (needs hardware/key) | Logic passed simulation; real tracker check pending (B-07) |
| P2-06 | Overspeed, harsh braking & sudden acceleration *(GPS delta estimate)* | Passed in simulation only | `test_phase2_...` (real tracker validation: B-07) |
| P2-07 | Trusted family invites (accept/decline/revoke) | Passed in simulation only | `test_phase2_...` |
| P2-08 | **Strict privacy:** contacts see ONLY alert + snapshot location (never live/trips) | Passed in simulation only | Verified 403 on `/live`, `/history`, `/trips`, `/vehicles/{id}` |
| P2-09 | Voice/push alerts when app closed (FCM channels) | Blocked (needs hardware/key) | Sender ready; needs new Firebase project (`BLOCKERS.md` B-04) |
| P2-10 | Emergency Share Location Snapshot button on Home *(extra feature)* | Passed in simulation only | `share_plus` button wired in `HomeScreen` |

---

## Phase 3 — Ownership (Fuel, Costs, Documents & Maintenance)

| ID | Feature | Status | Evidence |
|---|---|---|---|
| P3-01 | Daily city fuel price provider (swappable 1 file, no scraping) + fallback to last saved price + date | Blocked (needs hardware/key) | Fallback verified in simulation; API key needed (B-05) |
| P3-02 | Trip fuel cost labelled `"Estimate"` | Passed in simulation only | `test_phase3_...` |
| P3-03 | Real Fuel Fill-up Log + spend `fl_chart` bar chart *(extra feature)* | Passed in simulation only | `test_phase3_...` + `FuelOwnershipPanel` |
| P3-04 | Parking Pin Note per car *(extra feature)* | Passed in simulation only | `ParkingPinCard` persisted locally |
| P3-05 | Documents (Insurance, PUC, RC, FC) with countdown badges | Passed in simulation only | `test_phase3_...` + `VehicleScreen` Docs |
| P3-06 | Maintenance reminders (Service, Oil, Tyres, Custom) | Passed in simulation only | `test_phase3_...` + `VehicleScreen` Care |
| P3-07 | Real fuel tank level % & unusual fuel drop | Blocked (needs hardware/key) | Shows `"Not available"` until sensor/OBD added (B-08) |

---

## Phase 4 — Smart Features & Support

| ID | Feature | Status | Evidence |
|---|---|---|---|
| P4-01 | Tamil, Tanglish & English voice assistant (`speech_to_text`, `flutter_tts`, no paid AI) | Passed in simulation only | `voice_intent_matcher` unit tests passed; real mic test pending (B-10) |
| P4-02 | Rule-based driving risk warnings (never claims to predict accidents) | Passed in simulation only | `test_phase4_...` |
| P4-03 | Vehicle health & fault codes (DTCs) | Blocked (needs hardware/key) | Shows `"Not available"` until OBD hardware added (B-08) |
| P4-04 | In-app Help FAQ & Support Ticket form (no 24/7 promise) | Passed in simulation only | `test_phase4_...` + `ProfileScreen` |

---

## Phase 5 — Remote Engine Cut-off (Switched OFF Until Relay Tested)

| ID | Feature | Status | Evidence |
|---|---|---|---|
| P5-01 | Disabled by default (`ENGINE_CUTOFF_ENABLED=false`) & hidden in release builds | Passed in simulation only | `test_phase5_engine_safety_interlocks` + `kReleaseMode` guard |
| P5-02 | Safety interlock: fresh reading + `speed == 0` + `ignition == false` required; never queued | Passed in simulation only | Moving, ignition-ON, stale, missing all return 409 |
| P5-03 | Password re-verification + confirm + audit log + reply required before `"done"` + Restore | Passed in simulation only | `test_phase5_engine_safety_interlocks` |
| P5-04 | Real bench-relay test & installer wiring | Blocked (needs hardware/key) | Tracked in `BLOCKERS.md` B-09 |
