# Find My Vehicle — Feature Checklist & Test Tracker

Last updated: 2026-12-28  
Design choice: **Aurora Slate** (Android mobile app, portrait, 360–430dp wide, 5 bottom tabs: Home, Trips, Safety, Vehicle, Profile; Voice button opens Assistant).

> **Status Legend**
> - `Not started` — not built yet
> - `In progress` — currently being built
> - `Passed in simulation only` — automated tests and/or car simulator passed
> - `Passed on real device` — tested on a real Android phone and real car/tracker
> - `Failed` — test failed; needs fix
> - `Needs hardware` — depends on GPS tracker capabilities, sensors, or relay not yet verified/fitted

> **Honesty & Hardware Rules**
> - Never change any server setting on the GPS tracker until confirmed with the seller.
> - Do not promise engine cut-off, tamper, or driving-behaviour alerts until tested on the real GPS tracker.
> - Never show fake data. If the GPS tracker/sensor cannot provide a value, show **"Not available"**.
> - **Trusted contacts privacy:** Accepted contacts receive **only the alert and the location snapshot inside that alert**. They must **never** see live tracking or trip history.

---

## Design & Setup

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| D-01 | Aurora Slate design chosen; preview controls & other 2 styles removed | User choice | Passed in simulation only | `flutter_app/lib/previews/` removed; Aurora Slate is sole app theme |
| D-02 | Android portrait layout (360–430dp wide), nothing clipped behind bottom bar | User choice | Passed in simulation only | `flutter test test/widget_test.dart` passed at 360×800 and 430×932 |
| D-03 | 5 bottom tabs: Home, Trips, Safety, Vehicle, Profile; Voice button opens Assistant | User choice | Passed in simulation only | Verified in `widget_test.dart` (2026-12-29) |
| D-04 | Home shows car status & larger live map first, then quick actions & KPIs | User choice | Passed in simulation only | Widget test asserts `carY < mapY < qaY` |
| D-05 | Light and dark mode moved into Profile (persisted) | User choice | Passed in simulation only | Switch verified in `widget_test.dart` |
| D-06 | Tamil and English language toggle moved into Profile (persisted) | User choice | Passed in simulation only | Toggle verified in `widget_test.dart` |
| D-07 | Good loading, empty, offline, and error screens; every button does something real | Prompt | Passed in simulation only | Verified in Phase 1 app screens |
| S-01 | JDK 17 configured for Android builds | User choice | Not started | Gradle already targets Java 17; run `flutter config --jdk-dir` for local JDK 17 |
| S-02 | Safe Traccar dual-forward relay (backup, auto-restart, pre-switch test, undo steps) | User choice | Not started | Plan in `docs/traccar_relay_plan.md` — Azure untouched |

---

## Phase 1 — Core Tracking & Auth

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| P1-01 | Sign up and login with email & password (Supabase Auth; no phone-only login) | Prompt | Passed in simulation only | `AuthScreen` widget test + backend JWT test (`test_phase1.py`) |
| P1-02 | Add, edit, delete one or more cars (multi-device management) | Overview, Deck, Prompt | Passed in simulation only | `test_vehicle_crud_and_tracker_linking_rules` |
| P1-03 | Car mileage & city profile (photo upload ready in schema) | Prompt | Passed in simulation only | Schema + `vehicles.py` + `VehicleScreen` |
| P1-04 | Link GPS tracker by IMEI (1 tracker = 1 account) with one-time activation code (proof of ownership) | Prompt | Passed in simulation only | Wrong code 403 & duplicate IMEI 409 verified in `test_phase1.py` |
| P1-05 | Live location on Google Maps (safe fallback message when Maps key is not yet added) | Overview, Deck, Prompt | Passed in simulation only | `VehicleMapCard` built with honest fallback when `HAS_MAPS_KEY=false` |
| P1-06 | Live speed, movement status (Moving/Idle/Parked/Offline), last updated time | Overview, Deck, Prompt | Passed in simulation only | Verified in `test_phase1.py` & `widget_test.dart` |
| P1-07 | Trip history: start/end time, routes on map, distance, duration | Overview, Deck, Prompt | Passed in simulation only | Verified in `test_stale_timestamp_marked_offline_and_trip_recorded` |
| P1-08 | Row Level Security (RLS) on every Supabase table | Prompt | Passed in simulation only | Policies written in `database/schema.sql` (apply in new Supabase project) |
| P1-09 | Backend verifies Supabase JWT & car ownership on every request | Prompt | Passed in simulation only | Verified in `test_health_and_auth_required` |
| P1-10 | Cross-user isolation test: User A cannot view or control User B's car | Prompt | Passed in simulation only | `test_cross_user_isolation` (403 on every route) |
| P1-11 | Authenticated Traccar position ingest (shared secret, ignores unknown IMEIs) | Prompt | Passed in simulation only | `test_traccar_forward_secret_knots_and_unknown_imei` |
| P1-12 | Freshness check (`isLiveTimestamp`) — never show stale GPS as live | Prompt | Passed in simulation only | Python & Dart unit tests pass |
| P1-13 | Car simulator script driving real ingest + trip detection | User choice | Passed in simulation only | `backend/scripts/simulate_vehicle.py` |

---

## Phase 2 — Safety, Alerts & Family Privacy

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| P2-01 | Geofence creation (circle, radius, enter/exit toggles) | Overview, Deck, Prompt | Not started | — |
| P2-02 | Geofence entry and exit alerts | Overview, Deck, Prompt | Not started | — |
| P2-03 | Unexpected movement (theft) alerts | Overview, Deck, Prompt | Not started | — |
| P2-04 | GPS tracker disconnected / power-cut / tampered alerts *(only if tracker supports them)* | Overview, Deck, Prompt | Needs hardware | Verify on real tracker first |
| P2-05 | Overspeed alerts *(only if data supports it)* | Overview, Deck, Prompt | Needs hardware | Verify speed quality on real tracker |
| P2-06 | Harsh braking & sudden acceleration alerts *(only if data supports it)* | Overview, Deck, Prompt | Needs hardware | Verify packet fields on real tracker |
| P2-07 | Trusted family contacts: invite & explicit accept/decline flow | Overview, Deck, Prompt | Not started | — |
| P2-08 | **Privacy guard:** Trusted contacts receive **only the alert & alert location snapshot** — NEVER live tracking or trip history | User choice | Not started | RLS rule documented in `database/schema.sql` |
| P2-09 | Voice alerts when app is closed (FCM high-priority + Android channels, within OS limits) | Prompt | Not started | — |
| P2-10 | Alert history feed + read/unread state + bilingual templates (ta/en) | Prompt | Not started | — |

---

## Phase 3 — Ownership (Fuel & Renewals)

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| P3-01 | Fuel price API comparison (free limits, price, reliability; no scraping) | Prompt | Not started | — |
| P3-02 | Daily backend fetch of petrol & diesel price by user's city (swappable single provider file) | Prompt | Not started | — |
| P3-03 | Save fuel prices in DB; app reads only from backend; fallback to last price + date if fetch fails | Prompt | Not started | — |
| P3-04 | Trip fuel cost = distance ÷ mileage × today's price, labelled **"Estimate"** | Prompt | Not started | — |
| P3-05 | Fuel level % & unusual fuel-drop alert *(only if sensor/vehicle data exists; else "Not available")* | Overview, Deck, Prompt | Needs hardware | Needs fuel sensor or OBD/CAN |
| P3-06 | Document expiry reminders: Insurance, PUC, RC, FC (where applicable) | Overview, Deck, Prompt | Not started | — |
| P3-07 | Maintenance reminders: Service, Oil change, Tyres, custom owner tasks | Overview, Deck, Prompt | Not started | — |
| P3-08 | Advance reminder notifications before due date | Overview, Deck, Prompt | Not started | — |

---

## Phase 4 — Smart Features & Support

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| P4-01 | Tamil & English voice assistant (`speech_to_text`, `flutter_tts`, keyword matching, no paid AI) | Overview, Deck, Prompt | Not started | — |
| P4-02 | Voice queries: location, last trip, alerts, fuel price, renewal dates | Prompt | Not started | — |
| P4-03 | Rule-based driving risk warnings (does **not** claim to predict accidents) | Overview, Deck, Prompt | Not started | — |
| P4-04 | Vehicle health, battery voltage & fault codes *(only if hardware supports it; else "Not available")* | Overview, Deck, Prompt | Needs hardware | Likely needs OBD-II / CAN interface |
| P4-05 | In-app Help & FAQ page (Tamil & English) | Prompt | Not started | — |
| P4-06 | In-app Support Ticket form (no 24/7 support promise) | Overview, Deck, Prompt | Not started | — |

---

## Phase 5 — Remote Engine Cut-off (LAST — after all else passes)

| ID | Feature | Source | Status | Test Evidence |
|---|---|---|---|---|
| P5-01 | Verify GPS tracker supports relay output; install bench relay first | User choice, Prompt | Needs hardware | Not promised until tested on bench relay |
| P5-02 | Safety interlock: allow cut-off ONLY when fresh reading shows `speed == 0` AND `ignition == false` | Overview, Deck, Prompt | Not started | — |
| P5-03 | Refuse & NEVER queue command if data is old, missing, or tracker is offline | Prompt | Not started | — |
| P5-04 | Re-enter password + explicit confirm dialog before sending cut-off | Prompt | Not started | — |
| P5-05 | Audit log: who requested, when, speed/ignition at request, tracker reply | Prompt | Not started | — |
| P5-06 | Show "Done" only after tracker confirms reply | Prompt | Not started | — |
| P5-07 | Safe "Restore engine" button with confirmation & audit trail | Prompt | Not started | — |
| P5-08 | Full second regression check across Phases 1–5 | Prompt | Not started | — |
