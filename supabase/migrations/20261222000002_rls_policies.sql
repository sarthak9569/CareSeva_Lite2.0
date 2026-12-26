-- CareSeva Lite — Migration 002: Row Level Security (RLS) & Access Helpers

-- ---------------------------------------------------------------------------
-- SECURITY DEFINER authorization helpers (prevent RLS recursion)
-- ---------------------------------------------------------------------------
create or replace function public.is_clinic_owner(p_clinic_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.clinics c
    join public.doctors d on d.id = c.doctor_id
    where c.id = p_clinic_id
      and d.user_id = p_user_id
  );
$$;

create or replace function public.is_clinic_member(p_clinic_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.clinic_memberships m
    where m.clinic_id = p_clinic_id
      and m.patient_id = p_user_id
  );
$$;

revoke all on function public.is_clinic_owner(uuid, uuid) from public;
grant execute on function public.is_clinic_owner(uuid, uuid) to authenticated;

revoke all on function public.is_clinic_member(uuid, uuid) from public;
grant execute on function public.is_clinic_member(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Enable RLS on EVERY public table
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.doctors enable row level security;
alter table public.clinics enable row level security;
alter table public.queue_sessions enable row level security;
alter table public.appointments enable row level security;
alter table public.clinic_memberships enable row level security;
alter table public.queue_events enable row level security;

-- Revoke broad default privileges from anon/authenticated; grant only what RLS permits
revoke all on all tables in schema public from anon;
revoke insert, update, delete, truncate on public.queue_sessions from authenticated;
revoke insert, update, delete, truncate on public.appointments from authenticated;
revoke insert, update, delete, truncate on public.queue_events from authenticated;

-- ---------------------------------------------------------------------------
-- profiles policies
-- ---------------------------------------------------------------------------
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
  on public.profiles for select
  to authenticated
  using (id = auth.uid());

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles for insert
  to authenticated
  with check (id = auth.uid());

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- ---------------------------------------------------------------------------
-- doctors policies
-- ---------------------------------------------------------------------------
drop policy if exists "doctors_select_own" on public.doctors;
create policy "doctors_select_own"
  on public.doctors for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists "doctors_insert_own" on public.doctors;
create policy "doctors_insert_own"
  on public.doctors for insert
  to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.role = 'doctor'
    )
  );

drop policy if exists "doctors_update_own" on public.doctors;
create policy "doctors_update_own"
  on public.doctors for update
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- clinics policies
-- Owners manage their own clinics. Joined patients can read clinic metadata.
-- Discovery by clinic_code goes through lookup_clinic_by_code RPC to prevent scraping.
-- ---------------------------------------------------------------------------
drop policy if exists "clinics_select_owner_or_member" on public.clinics;
create policy "clinics_select_owner_or_member"
  on public.clinics for select
  to authenticated
  using (
    public.is_clinic_owner(id, auth.uid())
    or public.is_clinic_member(id, auth.uid())
  );

drop policy if exists "clinics_update_owner" on public.clinics;
create policy "clinics_update_owner"
  on public.clinics for update
  to authenticated
  using (public.is_clinic_owner(id, auth.uid()))
  with check (public.is_clinic_owner(id, auth.uid()));

-- Note: INSERT into clinics is performed strictly via create_clinic RPC so
-- clinic_code generation and initial queue_session creation are atomic.

-- ---------------------------------------------------------------------------
-- queue_sessions policies (NO PII columns; safe for Realtime subscription)
-- ---------------------------------------------------------------------------
drop policy if exists "queue_sessions_select_owner_or_member" on public.queue_sessions;
create policy "queue_sessions_select_owner_or_member"
  on public.queue_sessions for select
  to authenticated
  using (
    public.is_clinic_owner(clinic_id, auth.uid())
    or public.is_clinic_member(clinic_id, auth.uid())
  );

-- ---------------------------------------------------------------------------
-- appointments policies
-- Patients can ONLY read their own appointments. Doctors read their clinic's.
-- ALL writes (booking, calling, skipping, recalling, completing, cancelling)
-- MUST go through SECURITY DEFINER RPC functions.
-- ---------------------------------------------------------------------------
drop policy if exists "appointments_select_patient_or_owner" on public.appointments;
create policy "appointments_select_patient_or_owner"
  on public.appointments for select
  to authenticated
  using (
    patient_id = auth.uid()
    or public.is_clinic_owner(clinic_id, auth.uid())
  );

-- ---------------------------------------------------------------------------
-- clinic_memberships policies
-- ---------------------------------------------------------------------------
drop policy if exists "memberships_select_self_or_owner" on public.clinic_memberships;
create policy "memberships_select_self_or_owner"
  on public.clinic_memberships for select
  to authenticated
  using (
    patient_id = auth.uid()
    or public.is_clinic_owner(clinic_id, auth.uid())
  );

drop policy if exists "memberships_delete_self" on public.clinic_memberships;
create policy "memberships_delete_self"
  on public.clinic_memberships for delete
  to authenticated
  using (patient_id = auth.uid());

-- ---------------------------------------------------------------------------
-- queue_events policies (doctor audit log only)
-- ---------------------------------------------------------------------------
drop policy if exists "queue_events_select_owner" on public.queue_events;
create policy "queue_events_select_owner"
  on public.queue_events for select
  to authenticated
  using (public.is_clinic_owner(clinic_id, auth.uid()));
