-- =====================================================================
-- Phase 4 Migration: Diagnostics, Support Tickets & Account Audit Events
-- Run AFTER 20261229_002_phase3_ownership.sql.
-- =====================================================================

create table if not exists public.vehicle_diagnostics (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  dtc_code text,
  description text,
  battery_v double precision,
  source text not null default 'obd',
  recorded_at timestamptz not null default now()
);

create index if not exists idx_diag_vehicle_time on public.vehicle_diagnostics(vehicle_id, recorded_at desc);
alter table public.vehicle_diagnostics enable row level security;

create policy "diagnostics_owner_select"
  on public.vehicle_diagnostics for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = vehicle_diagnostics.vehicle_id and v.owner_id = auth.uid()
    )
  );

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  vehicle_id uuid references public.vehicles(id) on delete set null,
  subject text not null,
  message text not null,
  status text not null default 'open' check (status in ('open', 'in_review', 'resolved')),
  created_at timestamptz not null default now()
);

create index if not exists idx_tickets_user on public.support_tickets(user_id, created_at desc);
alter table public.support_tickets enable row level security;

create policy "tickets_owner_select"
  on public.support_tickets for select
  using (auth.uid() = user_id);

create policy "tickets_owner_insert"
  on public.support_tickets for insert
  with check (auth.uid() = user_id);
