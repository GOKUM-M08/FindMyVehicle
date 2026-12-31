-- =====================================================================
-- Security Hardening Migration (Run AFTER schema.sql and 001..004)
--
-- Fixes remaining client-side RLS & privilege gaps for anon/authenticated
-- roles. The FastAPI backend uses service_role and is unaffected.
--
-- Summary:
--   1. vehicles: block direct INSERT and UPDATE of imei and ownership/
--      identity columns for anon and authenticated. Only the backend
--      (after verifying an activation code) may link/unlink a tracker.
--   2. profiles: restrict direct INSERT/UPDATE to safe profile columns
--      (cannot overwrite profiles.email or timestamps directly).
--   3. trusted_contacts: remove contacts_recipient_select_own (app reads
--      invites and shared alerts ONLY via the FastAPI backend) and
--      prevent owners from setting status='accepted', contact_user_id,
--      or responded_at directly on INSERT or UPDATE.
--   4. support_tickets: require vehicle ownership when vehicle_id is
--      provided and force status='open' on INSERT; block client UPDATE/
--      DELETE.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. public.vehicles — block direct INSERT & UPDATE of imei / owner_id
-- ---------------------------------------------------------------------
drop policy if exists "vehicles_owner_insert" on public.vehicles;
create policy "vehicles_owner_insert"
  on public.vehicles for insert
  with check (
    auth.uid() = owner_id
    and imei is null
  );

drop policy if exists "vehicles_owner_update" on public.vehicles;
create policy "vehicles_owner_update"
  on public.vehicles for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

revoke all on public.vehicles from anon;
revoke insert, update, delete on public.vehicles from authenticated;
grant select, delete on public.vehicles to authenticated;
grant insert (owner_id, name, reg_number, make_model, fuel_type, mileage_kmpl, city, photo_url)
  on public.vehicles to authenticated;
grant update (name, reg_number, make_model, fuel_type, mileage_kmpl, city, photo_url)
  on public.vehicles to authenticated;

-- ---------------------------------------------------------------------
-- 2. public.profiles — allow users to edit only safe profile columns
--    (handle_new_user() trigger is security definer, so sign-up still
--    populates profiles.email from auth.users automatically.)
-- ---------------------------------------------------------------------
revoke all on public.profiles from anon;
revoke insert, update, delete on public.profiles from authenticated;
grant select on public.profiles to authenticated;
grant insert (id, full_name, city, language, theme_mode)
  on public.profiles to authenticated;
grant update (full_name, city, language, theme_mode)
  on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- 3. public.trusted_contacts — lock status & recipient fields; remove
--    direct recipient SELECT policy (invites & shared alerts are served
--    exclusively via the FastAPI backend using verified emails).
--    Note: Because contacts_recipient_select_own is removed, direct
--    PostgREST reads of public.alerts by an accepted contact will no
--    longer match the subquery on trusted_contacts; the app already
--    uses GET /api/contacts/alerts through the backend instead.
-- ---------------------------------------------------------------------
drop policy if exists "contacts_recipient_select_own" on public.trusted_contacts;
drop policy if exists "contacts_owner_all" on public.trusted_contacts;
drop policy if exists "contacts_owner_select" on public.trusted_contacts;
drop policy if exists "contacts_owner_insert" on public.trusted_contacts;
drop policy if exists "contacts_owner_update" on public.trusted_contacts;
drop policy if exists "contacts_owner_delete" on public.trusted_contacts;

create policy "contacts_owner_select"
  on public.trusted_contacts for select
  using (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id
        and v.owner_id = auth.uid()
    )
  );

create policy "contacts_owner_insert"
  on public.trusted_contacts for insert
  with check (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id
        and v.owner_id = auth.uid()
    )
    and status = 'pending'
    and contact_user_id is null
    and responded_at is null
  );

create policy "contacts_owner_update"
  on public.trusted_contacts for update
  using (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id
        and v.owner_id = auth.uid()
    )
  )
  with check (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id
        and v.owner_id = auth.uid()
    )
  );

create policy "contacts_owner_delete"
  on public.trusted_contacts for delete
  using (
    auth.uid() = owner_id
    and exists (
      select 1 from public.vehicles v
      where v.id = trusted_contacts.vehicle_id
        and v.owner_id = auth.uid()
    )
  );

revoke all on public.trusted_contacts from anon;
revoke insert, update, delete on public.trusted_contacts from authenticated;
grant select, delete on public.trusted_contacts to authenticated;
grant insert (vehicle_id, owner_id, contact_email, contact_name, alert_types)
  on public.trusted_contacts to authenticated;
grant update (contact_name, alert_types)
  on public.trusted_contacts to authenticated;

-- ---------------------------------------------------------------------
-- 4. public.support_tickets — verify vehicle ownership & force 'open'
-- ---------------------------------------------------------------------
drop policy if exists "tickets_owner_insert" on public.support_tickets;
create policy "tickets_owner_insert"
  on public.support_tickets for insert
  with check (
    auth.uid() = user_id
    and status = 'open'
    and (
      vehicle_id is null
      or exists (
        select 1 from public.vehicles v
        where v.id = support_tickets.vehicle_id
          and v.owner_id = auth.uid()
      )
    )
  );

revoke all on public.support_tickets from anon;
revoke insert, update, delete on public.support_tickets from authenticated;
grant select on public.support_tickets to authenticated;
grant insert (user_id, vehicle_id, subject, message)
  on public.support_tickets to authenticated;
