-- CareSeva Lite — Migration 006: Queue Engine Hardening, Idempotency & Rollover Guard
-- Additive, non-destructive migration preserving all existing clinic & queue records.

-- ---------------------------------------------------------------------------
-- 1. Idempotency key store (prevents duplicate rows on network retries)
-- ---------------------------------------------------------------------------
create table if not exists public.idempotency_keys (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete cascade,
  operation text not null check (char_length(trim(operation)) >= 2),
  idempotency_key text not null check (char_length(trim(idempotency_key)) between 8 and 128),
  response_json jsonb not null,
  created_at timestamptz not null default now(),
  unique (actor_id, operation, idempotency_key)
);

create index if not exists idx_idempotency_keys_created_at
  on public.idempotency_keys (created_at);

alter table public.idempotency_keys enable row level security;
revoke all on public.idempotency_keys from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Track clinic last_opened_date for safe midnight rollover
-- ---------------------------------------------------------------------------
alter table public.clinics
  add column if not exists last_opened_date date;

update public.clinics
set last_opened_date = public._compute_clinic_today(timezone)
where is_open = true
  and last_opened_date is null;

-- Roll over stale open clinics when initializing a brand-new day session
create or replace function public._ensure_queue_session(p_clinic_id uuid, p_date date)
returns public.queue_sessions
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
  v_effective_open boolean;
begin
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
  end if;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  v_effective_open := v_clinic.is_open;

  -- If the clinic was left open from a previous local calendar date, close it
  -- automatically on rollover so the new day's session starts closed until opened.
  if p_date = v_today
     and v_clinic.is_open
     and coalesce(v_clinic.last_opened_date, p_date - 1) < v_today then
    update public.clinics
    set is_open = false, updated_at = now()
    where id = p_clinic_id;
    v_effective_open := false;
  end if;

  insert into public.queue_sessions (
    clinic_id,
    session_date,
    is_clinic_open,
    is_paused,
    is_accepting_bookings
  )
  values (
    p_clinic_id,
    p_date,
    v_effective_open,
    v_clinic.is_queue_paused,
    v_clinic.is_accepting_bookings
  )
  on conflict (clinic_id, session_date) do nothing;

  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = p_date;

  return v_session;
end;
$$;

revoke all on function public._ensure_queue_session(uuid, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Unified atomic queue slot allocator (shared by online + walk-in RPCs)
-- ---------------------------------------------------------------------------
create or replace function public._allocate_next_queue_slot(
  p_clinic_id uuid,
  p_check_duplicate_patient_id uuid default null
)
returns table (
  clinic_id uuid,
  clinic_name text,
  clinic_code text,
  doctor_display_name text,
  average_consultation_duration integer,
  daily_patient_capacity integer,
  session_id uuid,
  session_date date,
  next_queue_number integer
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
  v_active_count int;
  v_next_qnum int;
begin
  -- Consistent lock ordering: clinics (SHARE) -> queue_sessions (UPDATE)
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id
  for share;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
  end if;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  perform public._ensure_queue_session(p_clinic_id, v_today);

  -- Re-read clinic open state in case rollover closed a stale clinic
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id
  for share;

  if not v_clinic.is_open then
    raise exception 'This clinic is currently closed and not accepting bookings.'
      using errcode = '22023';
  end if;

  select * into v_session
  from public.queue_sessions
  where public.queue_sessions.clinic_id = p_clinic_id
    and public.queue_sessions.session_date = v_today
  for update;

  if not v_session.is_accepting_bookings or not v_clinic.is_accepting_bookings then
    raise exception 'New bookings are temporarily paused by the clinic.'
      using errcode = '22023';
  end if;

  if p_check_duplicate_patient_id is not null then
    if exists (
      select 1 from public.appointments a
      where a.clinic_id = p_clinic_id
        and a.patient_id = p_check_duplicate_patient_id
        and a.appointment_date = v_today
        and a.status in ('waiting', 'consulting', 'skipped')
    ) then
      raise exception 'You already have an active appointment at this clinic today.'
        using errcode = '23505';
    end if;
  end if;

  select count(*) into v_active_count
  from public.appointments a
  where a.queue_session_id = v_session.id
    and a.status <> 'cancelled';

  if v_active_count >= v_clinic.daily_patient_capacity then
    raise exception 'Today''s booking capacity (% patients) has been reached.', v_clinic.daily_patient_capacity
      using errcode = '22023';
  end if;

  v_next_qnum := v_session.last_issued_queue_number + 1;

  update public.queue_sessions
  set last_issued_queue_number = v_next_qnum
  where id = v_session.id;

  return query select
    v_clinic.id,
    v_clinic.clinic_name,
    v_clinic.clinic_code,
    v_clinic.doctor_display_name,
    v_clinic.average_consultation_duration,
    v_clinic.daily_patient_capacity,
    v_session.id,
    v_today,
    v_next_qnum;
end;
$$;

revoke all on function public._allocate_next_queue_slot(uuid, uuid) from public, anon, authenticated;

-- Stamp last_opened_date when doctor opens the clinic
create or replace function public.set_clinic_open_status(
  p_clinic_id uuid,
  p_is_open boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_today := public._compute_clinic_today(v_clinic.timezone);

  update public.clinics
  set
    is_open = p_is_open,
    last_opened_date = case when p_is_open then v_today else last_opened_date end,
    updated_at = now()
  where id = p_clinic_id
  returning * into v_clinic;

  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  update public.queue_sessions
  set
    is_clinic_open = p_is_open,
    version = version + 1,
    updated_at = now()
  where id = v_session.id
  returning * into v_session;

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    case when p_is_open then 'clinic_opened' else 'clinic_closed' end
  );

  return jsonb_build_object(
    'is_open', v_clinic.is_open,
    'session_id', v_session.id,
    'session_date', v_today,
    'version', v_session.version
  );
end;
$$;
