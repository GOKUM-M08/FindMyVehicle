-- =====================================================================
-- Find My Vehicle — Supabase PostgreSQL Schema (Phase 1 Core)
-- Every table has Row Level Security (RLS) ENABLED.
--
-- Privacy Rules:
--   1. Only a vehicle's owner can read/write their car, live location,
--      location history, trips, and settings.
--   2. One GPS tracker IMEI can belong to only ONE account (UNIQUE).
--   3. Linking an IMEI requires a valid one-time activation code verified
--      by the backend (service_role only — zero direct client access).
--   4. Future trusted contacts (Phase 2) will ONLY receive alert rows
--      addressed to them (with the location snapshot inside the alert)
--      and MUST NEVER have access to vehicle_live_state, location_history,
--      or trips.
-- =====================================================================

create extension if not exists "pgcrypto";

-- 1. PROFILES (1 row per Supabase Auth user)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  email text,
  city text,
  language text not null default 'en' check (language in ('en', 'ta')),
  theme_mode text not null default 'light' check (theme_mode in ('light', 'dark')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles_select_own"
  on public.profiles for select
  using (auth.uid() = id);

create policy "profiles_insert_own"
  on public.profiles for insert
  with check (auth.uid() = id);

create policy "profiles_update_own"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- Auto-create profile row when a new user signs up with email/password
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 2. DEVICE ACTIVATION CODES (proof of ownership — backend service_role ONLY)
create table if not exists public.device_activation_codes (
  id uuid primary key default gen_random_uuid(),
  imei text not null unique,
  code_hash text not null,
  is_used boolean not null default false,
  claimed_by uuid references auth.users(id) on delete set null,
  claimed_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.device_activation_codes enable row level security;
-- Intentionally NO client policies: only backend service_role can access.

-- 3. VEHICLES (owner-only CRUD; 1 IMEI = 1 account)
create table if not exists public.vehicles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  reg_number text,
  make_model text,
  fuel_type text not null default 'petrol' check (fuel_type in ('petrol', 'diesel', 'cng', 'ev', 'other')),
  mileage_kmpl double precision check (mileage_kmpl is null or mileage_kmpl > 0),
  city text,
  photo_url text,
  imei text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_vehicles_owner on public.vehicles(owner_id);
create index if not exists idx_vehicles_imei on public.vehicles(imei) where imei is not null;

alter table public.vehicles enable row level security;

create policy "vehicles_owner_select"
  on public.vehicles for select
  using (auth.uid() = owner_id);

create policy "vehicles_owner_insert"
  on public.vehicles for insert
  with check (auth.uid() = owner_id);

create policy "vehicles_owner_update"
  on public.vehicles for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

create policy "vehicles_owner_delete"
  on public.vehicles for delete
  using (auth.uid() = owner_id);

-- 4. VEHICLE LIVE STATE (1 row per vehicle; owner read-only, backend writes)
create table if not exists public.vehicle_live_state (
  vehicle_id uuid primary key references public.vehicles(id) on delete cascade,
  latitude double precision,
  longitude double precision,
  speed_kmh double precision,
  course double precision,
  ignition boolean,
  ext_power boolean,
  battery_v double precision,
  fuel_pct double precision,
  status text not null default 'offline' check (status in ('moving', 'idle', 'parked', 'offline')),
  fix_time timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.vehicle_live_state enable row level security;

create policy "live_state_owner_select"
  on public.vehicle_live_state for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = vehicle_live_state.vehicle_id
        and v.owner_id = auth.uid()
    )
  );
-- Inserts/updates come ONLY from the backend service_role key.

-- 5. LOCATION HISTORY (owner read-only, backend writes)
create table if not exists public.location_history (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  latitude double precision not null,
  longitude double precision not null,
  speed_kmh double precision not null default 0,
  course double precision,
  ignition boolean,
  recorded_at timestamptz not null default now()
);

create index if not exists idx_loc_history_vehicle_time
  on public.location_history(vehicle_id, recorded_at desc);

alter table public.location_history enable row level security;

create policy "loc_history_owner_select"
  on public.location_history for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = location_history.vehicle_id
        and v.owner_id = auth.uid()
    )
  );

-- 6. TRIPS (owner read-only, backend computes and writes)
create table if not exists public.trips (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  started_at timestamptz not null,
  ended_at timestamptz,
  is_active boolean not null default true,
  distance_km double precision not null default 0,
  duration_sec integer not null default 0,
  avg_speed_kmh double precision,
  max_speed_kmh double precision,
  start_lat double precision,
  start_lon double precision,
  end_lat double precision,
  end_lon double precision,
  est_fuel_cost double precision,
  fuel_price_used double precision,
  created_at timestamptz not null default now()
);

create index if not exists idx_trips_vehicle_started
  on public.trips(vehicle_id, started_at desc);

alter table public.trips enable row level security;

create policy "trips_owner_select"
  on public.trips for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = trips.vehicle_id
        and v.owner_id = auth.uid()
    )
  );

-- Enable Realtime (run in Supabase Dashboard -> Database -> Replication if needed)
-- alter publication supabase_realtime add table public.vehicle_live_state;
