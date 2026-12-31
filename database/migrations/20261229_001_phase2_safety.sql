-- =====================================================================
-- Phase 2 Migration: Safety, Geofences, Alerts & Trusted Contacts
-- Run AFTER database/schema.sql.
--
-- STRICT TRUSTED-CONTACT PRIVACY GUARANTEE:
--   Accepted trusted contacts can SELECT ONLY alert rows whose type is
--   enabled in their accepted trusted_contacts record (including the
--   single location snapshot stored inside alerts.data).
--   They have ZERO access to vehicles, vehicle_live_state,
--   location_history, or trips.
-- =====================================================================

create table if not exists public.geofences (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  name text not null,
  center_lat double precision not null,
  center_lon double precision not null,
  radius_m integer not null check (radius_m between 50 and 50000),
  alert_on_enter boolean not null default true,
  alert_on_exit boolean not null default true,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists idx_geofences_vehicle on public.geofences(vehicle_id);
alter table public.geofences enable row level security;

create policy "geofences_owner_all"
  on public.geofences for all
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = geofences.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = geofences.vehicle_id and v.owner_id = auth.uid()
    )
  );

create table if not exists public.alert_preferences (
  vehicle_id uuid primary key references public.vehicles(id) on delete cascade,
  overspeed_limit_kmh double precision not null default 80 check (overspeed_limit_kmh between 20 and 200),
  overspeed_enabled boolean not null default true,
  theft_alert_enabled boolean not null default true,
  tamper_alert_enabled boolean not null default true,
  driving_alerts_enabled boolean not null default false,
  night_guard_enabled boolean not null default false,
  night_start_hour integer not null default 23 check (night_start_hour between 0 and 23),
  night_end_hour integer not null default 5 check (night_end_hour between 0 and 23),
  updated_at timestamptz not null default now()
);

alter table public.alert_preferences enable row level security;

create policy "alert_prefs_owner_all"
  on public.alert_preferences for all
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = alert_preferences.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = alert_preferences.vehicle_id and v.owner_id = auth.uid()
    )
  );

create table if not exists public.trusted_contacts (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  contact_email text not null,
  contact_name text,
  contact_user_id uuid references auth.users(id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'revoked')),
  alert_types text[] not null default array['theft', 'geofence_exit', 'tamper', 'night_guard'],
  created_at timestamptz not null default now(),
  responded_at timestamptz
);

create index if not exists idx_trusted_contacts_vehicle on public.trusted_contacts(vehicle_id);
create index if not exists idx_trusted_contacts_email on public.trusted_contacts(lower(contact_email));
alter table public.trusted_contacts enable row level security;

create policy "contacts_owner_all"
  on public.trusted_contacts for all
  using (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id and v.owner_id = auth.uid()
    )
  );

create policy "contacts_recipient_select_own"
  on public.trusted_contacts for select
  using (
    contact_user_id = auth.uid()
    or lower(contact_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

-- Accept / decline MUST go only through the FastAPI backend (service_role),
-- which checks that the logged-in user's verified email matches the invite
-- and that the invite status is still 'pending'.

create table if not exists public.alerts (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  type text not null,
  severity text not null default 'warning' check (severity in ('info', 'warning', 'critical')),
  title_en text not null,
  title_ta text not null,
  body_en text not null,
  body_ta text not null,
  -- Snapshot ONLY: {lat, lon, captured_at, speed_kmh, source}
  data jsonb not null default '{}'::jsonb,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_alerts_vehicle_time on public.alerts(vehicle_id, created_at desc);
alter table public.alerts enable row level security;

create policy "alerts_owner_select"
  on public.alerts for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = alerts.vehicle_id and v.owner_id = auth.uid()
    )
  );

create policy "alerts_owner_update_read"
  on public.alerts for update
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = alerts.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = alerts.vehicle_id and v.owner_id = auth.uid()
    )
  );

revoke update on public.alerts from anon, authenticated;
grant update (is_read) on public.alerts to authenticated;

-- Accepted trusted contact sees ONLY matching alert rows (snapshot inside alerts.data).
create policy "alerts_accepted_contact_select"
  on public.alerts for select
  using (
    exists (
      select 1 from public.trusted_contacts tc
      where tc.vehicle_id = alerts.vehicle_id
        and tc.contact_user_id = auth.uid()
        and tc.status = 'accepted'
        and alerts.type = any(tc.alert_types)
    )
  );

create table if not exists public.fcm_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android',
  language text not null default 'en' check (language in ('en', 'ta')),
  updated_at timestamptz not null default now()
);

create index if not exists idx_fcm_tokens_user on public.fcm_tokens(user_id);
alter table public.fcm_tokens enable row level security;

create policy "fcm_tokens_owner_all"
  on public.fcm_tokens for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
