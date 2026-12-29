-- =====================================================================
-- Phase 3 Migration: Ownership (Fuel Prices, Logs, Documents & Maintenance)
-- Run AFTER 20261229_001_phase2_safety.sql.
-- =====================================================================

create table if not exists public.fuel_prices (
  id uuid primary key default gen_random_uuid(),
  city text not null,
  petrol_price double precision check (petrol_price is null or petrol_price > 0),
  diesel_price double precision check (diesel_price is null or diesel_price > 0),
  price_date date not null,
  provider text not null,
  fetched_at timestamptz not null default now(),
  unique (city, price_date)
);

create index if not exists idx_fuel_prices_city_date on public.fuel_prices(lower(city), price_date desc);
alter table public.fuel_prices enable row level security;

create policy "fuel_prices_auth_read"
  on public.fuel_prices for select
  using (auth.role() = 'authenticated');
-- Writes come ONLY from the backend daily job (service_role).

create table if not exists public.fuel_logs (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  fuel_type text not null default 'petrol' check (fuel_type in ('petrol', 'diesel', 'cng', 'ev')),
  litres double precision not null check (litres > 0),
  price_per_litre double precision not null check (price_per_litre > 0),
  total_cost double precision not null check (total_cost > 0),
  odometer_km double precision check (odometer_km is null or odometer_km >= 0),
  full_tank boolean not null default false,
  notes text,
  logged_at timestamptz not null default now()
);

create index if not exists idx_fuel_logs_vehicle_time on public.fuel_logs(vehicle_id, logged_at desc);
alter table public.fuel_logs enable row level security;

create policy "fuel_logs_owner_all"
  on public.fuel_logs for all
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = fuel_logs.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = fuel_logs.vehicle_id and v.owner_id = auth.uid()
    )
  );

create table if not exists public.vehicle_documents (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  doc_type text not null check (doc_type in ('insurance', 'puc', 'rc', 'fc', 'other')),
  doc_number text,
  expiry_date date not null,
  remind_days_before integer not null default 30 check (remind_days_before between 1 and 180),
  notes text,
  created_at timestamptz not null default now()
);

create index if not exists idx_vehicle_docs_vehicle_exp on public.vehicle_documents(vehicle_id, expiry_date);
alter table public.vehicle_documents enable row level security;

create policy "vehicle_docs_owner_all"
  on public.vehicle_documents for all
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = vehicle_documents.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = vehicle_documents.vehicle_id and v.owner_id = auth.uid()
    )
  );

create table if not exists public.maintenance_reminders (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  category text not null check (category in ('service', 'oil', 'tyres', 'battery', 'custom')),
  title text not null,
  due_date date,
  due_odometer_km double precision check (due_odometer_km is null or due_odometer_km >= 0),
  remind_days_before integer not null default 14 check (remind_days_before between 1 and 180),
  is_done boolean not null default false,
  notes text,
  created_at timestamptz not null default now()
);

create index if not exists idx_maint_vehicle_due on public.maintenance_reminders(vehicle_id, due_date);
alter table public.maintenance_reminders enable row level security;

create policy "maint_owner_all"
  on public.maintenance_reminders for all
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = maintenance_reminders.vehicle_id and v.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.vehicles v
      where v.id = maintenance_reminders.vehicle_id and v.owner_id = auth.uid()
    )
  );
