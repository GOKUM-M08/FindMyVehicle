# Database Migrations & Backup Plan

## Applying Migrations (Order Matters)
Do **NOT** run migrations automatically against the live database without backing up first.

1. `database/schema.sql` — Phase 1 core tables + RLS
2. `database/migrations/20261229_001_phase2_safety.sql` — Geofences, alerts, trusted contacts (strict snapshot-only privacy RLS), FCM tokens, alert prefs
3. `database/migrations/20261229_002_phase3_ownership.sql` — Fuel prices, fuel logs, vehicle documents, maintenance reminders
4. `database/migrations/20261229_003_phase4_smart.sql` — Vehicle diagnostics, support tickets, audit events
5. `database/migrations/20261229_004_phase5_engine.sql` — Engine command audit log (relay control stays OFF by default)

## Backup Strategy
- **Supabase Automated Backups:** Enable Daily Backups (and Point-in-Time Recovery when on Pro plan) inside Supabase Dashboard → Database → Backups.
- **Logical Export (manual/scheduled off-site backup):**
  Run from a secure machine with `SUPABASE_DB_URL` kept in environment variables (never in Git):
  ```bash
  pg_dump --format=custom --no-owner --no-privileges "$SUPABASE_DB_URL" -f "fmv_backup_$(date +%Y%m%d).dump"
  ```
- **Restore Test (once a month into a staging DB, never overwrite live blindly):**
  ```bash
  pg_restore --clean --if-exists --no-owner --dbname="$STAGING_DB_URL" fmv_backup_YYYYMMDD.dump
  ```
- **Encrypt backups** before storing outside Supabase (e.g., `age` or encrypted cloud storage).
