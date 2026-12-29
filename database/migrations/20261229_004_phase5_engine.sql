-- =====================================================================
-- Phase 5 Migration: Remote Engine Cut-off / Restore Audit Log
-- Run AFTER 20261229_003_phase4_smart.sql.
--
-- SAFETY RULE:
--   Engine cut-off stays DISABLED (ENGINE_CUTOFF_ENABLED=false) until
--   a compatible relay is fitted by a qualified installer and tested on
--   a bench relay first. Commands are never queued when stale/offline.
-- =====================================================================

create table if not exists public.engine_commands (
  id uuid primary key default gen_random_uuid(),
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  action text not null check (action in ('cutoff', 'restore')),
  speed_at_request double precision,
  ignition_at_request boolean,
  status text not null check (status in ('refused', 'pending_reply', 'done', 'failed')),
  refusal_reason text,
  tracker_reply text,
  is_simulation boolean not null default false,
  requested_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists idx_engine_cmds_vehicle_time on public.engine_commands(vehicle_id, requested_at desc);
alter table public.engine_commands enable row level security;

create policy "engine_cmds_owner_select"
  on public.engine_commands for select
  using (
    exists (
      select 1 from public.vehicles v
      where v.id = engine_commands.vehicle_id and v.owner_id = auth.uid()
    )
  );
-- Inserts/updates come ONLY from the safety-interlocked backend (service_role).
