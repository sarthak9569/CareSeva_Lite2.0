-- CareSeva Lite — Migration 007: Clinic-Level Role-Based Access Control (RBAC)
-- Adds owner, doctor, receptionist, and platform_admin roles enforced strictly
-- on the server side via RLS policies and SECURITY DEFINER authorization helpers.

-- ---------------------------------------------------------------------------
-- 1. Allow receptionist / platform_admin values in profiles.role
-- ---------------------------------------------------------------------------
alter table public.profiles
  drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('doctor', 'patient', 'receptionist', 'platform_admin'));

-- ---------------------------------------------------------------------------
-- 2. Table: clinic_staff (Owner / Doctor / Receptionist per clinic)
-- ---------------------------------------------------------------------------
create table if not exists public.clinic_staff (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('owner', 'doctor', 'receptionist')),
  is_active boolean not null default true,
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (clinic_id, user_id)
);

create index if not exists idx_clinic_staff_user
  on public.clinic_staff (user_id, is_active);

create index if not exists idx_clinic_staff_clinic_role
  on public.clinic_staff (clinic_id, role, is_active);

create trigger trg_clinic_staff_updated_at
  before update on public.clinic_staff
  for each row execute function public.handle_updated_at();

-- Backfill all existing clinic owners into clinic_staff
insert into public.clinic_staff (clinic_id, user_id, role, is_active, invited_by)
select c.id, d.user_id, 'owner', true, d.user_id
from public.clinics c
join public.doctors d on d.id = c.doctor_id
on conflict (clinic_id, user_id) do update set
  role = 'owner',
  is_active = true;

-- ---------------------------------------------------------------------------
-- 3. Table: platform_admins (managed exclusively via service role / SQL)
-- ---------------------------------------------------------------------------
create table if not exists public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  notes text,
  granted_at timestamptz not null default now()
);

alter table public.clinic_staff enable row level security;
alter table public.platform_admins enable row level security;

revoke all on public.clinic_staff from anon;
revoke insert, update, delete, truncate on public.clinic_staff from authenticated;
revoke all on public.platform_admins from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. SECURITY DEFINER RBAC Helpers
-- ---------------------------------------------------------------------------
create or replace function public.is_platform_admin(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.platform_admins pa
    where pa.user_id = p_user_id
  );
$$;

create or replace function public.get_clinic_role(p_clinic_id uuid, p_user_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (
      select cs.role
      from public.clinic_staff cs
      where cs.clinic_id = p_clinic_id
        and cs.user_id = p_user_id
        and cs.is_active = true
      limit 1
    ),
    (
      select 'owner'::text
      from public.clinics c
      join public.doctors d on d.id = c.doctor_id
      where c.id = p_clinic_id
        and d.user_id = p_user_id
      limit 1
    )
  );
$$;

create or replace function public.has_clinic_role(
  p_clinic_id uuid,
  p_user_id uuid,
  p_allowed_roles text[]
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.get_clinic_role(p_clinic_id, p_user_id) = any(p_allowed_roles), false);
$$;

create or replace function public.is_clinic_owner(p_clinic_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.has_clinic_role(p_clinic_id, p_user_id, array['owner']);
$$;

create or replace function public._assert_clinic_role(
  p_clinic_id uuid,
  p_allowed_roles text[]
)
returns table (
  clinic public.clinics,
  actor_role text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_clinic public.clinics;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  v_role := public.get_clinic_role(p_clinic_id, v_uid);
  if v_role is null or not (v_role = any(p_allowed_roles)) then
    raise exception 'You do not have permission to perform this clinic action.'
      using errcode = '42501';
  end if;

  select * into v_clinic
  from public.clinics
  where id = p_clinic_id;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
  end if;

  return query select v_clinic, v_role;
end;
$$;

revoke all on function public.is_platform_admin(uuid) from public, anon;
grant execute on function public.is_platform_admin(uuid) to authenticated;

revoke all on function public.get_clinic_role(uuid, uuid) from public, anon;
grant execute on function public.get_clinic_role(uuid, uuid) to authenticated;

revoke all on function public.has_clinic_role(uuid, uuid, text[]) from public, anon;
grant execute on function public.has_clinic_role(uuid, uuid, text[]) to authenticated;

revoke all on function public._assert_clinic_role(uuid, text[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Update RLS policies for staff-aware isolation
-- ---------------------------------------------------------------------------
drop policy if exists "clinic_staff_select_self_or_owner" on public.clinic_staff;
create policy "clinic_staff_select_self_or_owner"
  on public.clinic_staff for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.has_clinic_role(clinic_id, auth.uid(), array['owner'])
    or public.is_platform_admin(auth.uid())
  );

drop policy if exists "clinics_select_owner_or_member" on public.clinics;
create policy "clinics_select_owner_or_member"
  on public.clinics for select
  to authenticated
  using (
    public.has_clinic_role(id, auth.uid(), array['owner', 'doctor', 'receptionist'])
    or public.is_clinic_member(id, auth.uid())
    or public.is_platform_admin(auth.uid())
  );

drop policy if exists "clinics_update_owner" on public.clinics;
create policy "clinics_update_owner"
  on public.clinics for update
  to authenticated
  using (public.has_clinic_role(id, auth.uid(), array['owner']))
  with check (public.has_clinic_role(id, auth.uid(), array['owner']));

drop policy if exists "queue_sessions_select_owner_or_member" on public.queue_sessions;
create policy "queue_sessions_select_owner_or_member"
  on public.queue_sessions for select
  to authenticated
  using (
    public.has_clinic_role(clinic_id, auth.uid(), array['owner', 'doctor', 'receptionist'])
    or public.is_clinic_member(clinic_id, auth.uid())
    or public.is_platform_admin(auth.uid())
  );

drop policy if exists "appointments_select_patient_or_owner" on public.appointments;
create policy "appointments_select_patient_or_owner"
  on public.appointments for select
  to authenticated
  using (
    patient_id = auth.uid()
    or public.has_clinic_role(clinic_id, auth.uid(), array['owner', 'doctor', 'receptionist'])
  );

drop policy if exists "memberships_select_self_or_owner" on public.clinic_memberships;
create policy "memberships_select_self_or_owner"
  on public.clinic_memberships for select
  to authenticated
  using (
    patient_id = auth.uid()
    or public.has_clinic_role(clinic_id, auth.uid(), array['owner', 'doctor', 'receptionist'])
  );

drop policy if exists "queue_events_select_owner" on public.queue_events;
create policy "queue_events_select_owner"
  on public.queue_events for select
  to authenticated
  using (
    public.has_clinic_role(clinic_id, auth.uid(), array['owner', 'doctor'])
    or public.is_platform_admin(auth.uid())
  );

-- ---------------------------------------------------------------------------
-- 6. Automatically register creator as owner in clinic_staff on clinic creation
-- ---------------------------------------------------------------------------
create or replace function public._trg_add_clinic_owner_staff()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner_uid uuid;
begin
  select user_id into v_owner_uid from public.doctors where id = new.doctor_id;
  if v_owner_uid is not null then
    insert into public.clinic_staff (clinic_id, user_id, role, is_active, invited_by)
    values (new.id, v_owner_uid, 'owner', true, v_owner_uid)
    on conflict (clinic_id, user_id) do update set
      role = 'owner',
      is_active = true;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_clinics_owner_staff on public.clinics;
create trigger trg_clinics_owner_staff
  after insert on public.clinics
  for each row execute function public._trg_add_clinic_owner_staff();

revoke all on function public._trg_add_clinic_owner_staff() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7. Update get_doctor_clinics() to include staff roles
-- ---------------------------------------------------------------------------
create or replace function public.get_doctor_clinics()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select coalesce(
    jsonb_agg(
      to_jsonb(c) || jsonb_build_object('my_role', public.get_clinic_role(c.id, v_uid))
      order by c.created_at asc
    ),
    '[]'::jsonb
  )
  into v_result
  from public.clinics c
  where public.has_clinic_role(c.id, v_uid, array['owner', 'doctor', 'receptionist']);

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- 8. Staff Management RPCs (Owner only) & Platform Admin Summary RPC
-- ---------------------------------------------------------------------------
create or replace function public.list_clinic_staff(p_clinic_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_rows jsonb;
begin
  perform * from public._assert_clinic_role(p_clinic_id, array['owner']);

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', cs.id,
        'user_id', cs.user_id,
        'full_name', p.full_name,
        'mobile_number', p.mobile_number,
        'role', cs.role,
        'is_active', cs.is_active,
        'created_at', cs.created_at
      )
      order by
        case cs.role when 'owner' then 1 when 'doctor' then 2 else 3 end,
        cs.created_at asc
    ),
    '[]'::jsonb
  )
  into v_rows
  from public.clinic_staff cs
  join public.profiles p on p.id = cs.user_id
  where cs.clinic_id = p_clinic_id
    and cs.is_active = true;

  return v_rows;
end;
$$;

create or replace function public.add_clinic_staff_by_mobile(
  p_clinic_id uuid,
  p_mobile_number text,
  p_role text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_mobile text := trim(coalesce(p_mobile_number, ''));
  v_role text := lower(trim(coalesce(p_role, '')));
  v_target public.profiles;
  v_staff public.clinic_staff;
begin
  perform * from public._assert_clinic_role(p_clinic_id, array['owner']);

  if v_role not in ('doctor', 'receptionist') then
    raise exception 'Staff role must be doctor or receptionist.' using errcode = '22023';
  end if;

  select * into v_target
  from public.profiles
  where mobile_number = v_mobile;

  if not found then
    raise exception 'No CareSeva user found with that mobile number. Ask them to sign in once first.'
      using errcode = 'P0002';
  end if;

  if v_target.id = v_uid then
    raise exception 'You are already the owner of this clinic.' using errcode = '22023';
  end if;

  insert into public.clinic_staff (clinic_id, user_id, role, is_active, invited_by)
  values (p_clinic_id, v_target.id, v_role, true, v_uid)
  on conflict (clinic_id, user_id) do update set
    role = case when clinic_staff.role = 'owner' then 'owner' else excluded.role end,
    is_active = true,
    invited_by = excluded.invited_by,
    updated_at = now()
  returning * into v_staff;

  return jsonb_build_object(
    'id', v_staff.id,
    'user_id', v_target.id,
    'full_name', v_target.full_name,
    'mobile_number', v_target.mobile_number,
    'role', v_staff.role,
    'is_active', v_staff.is_active
  );
end;
$$;

create or replace function public.remove_clinic_staff(
  p_clinic_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target public.clinic_staff;
begin
  perform * from public._assert_clinic_role(p_clinic_id, array['owner']);

  select * into v_target
  from public.clinic_staff
  where clinic_id = p_clinic_id and user_id = p_user_id;

  if not found then
    raise exception 'Staff member not found.' using errcode = 'P0002';
  end if;

  if v_target.role = 'owner' then
    raise exception 'Clinic owner cannot be removed.' using errcode = '22023';
  end if;

  update public.clinic_staff
  set is_active = false, updated_at = now()
  where id = v_target.id;

  return jsonb_build_object('removed', true, 'user_id', p_user_id);
end;
$$;

create or replace function public.admin_get_platform_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_platform_admin(v_uid) then
    raise exception 'Platform admin access required.' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'total_clinics', (select count(*) from public.clinics),
    'open_clinics', (select count(*) from public.clinics where is_open = true),
    'total_profiles', (select count(*) from public.profiles),
    'total_appointments', (select count(*) from public.appointments),
    'online_appointments', (select count(*) from public.appointments where booking_source = 'online'),
    'walk_in_appointments', (select count(*) from public.appointments where booking_source = 'walk_in')
  );
end;
$$;
