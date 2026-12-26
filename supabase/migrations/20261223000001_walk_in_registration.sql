-- CareSeva Lite — Migration 005: Walk-in Patient Registration & Secure Ticket Tracking
-- Extends the unified `appointments` queue so online and walk-in patients share
-- ONE atomic FIFO queue per clinic per day without creating fake patient accounts.

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- 1. Extend public.appointments for walk-in support
-- ---------------------------------------------------------------------------
alter table public.appointments
  alter column patient_id drop not null;

alter table public.appointments
  add column if not exists booking_source text not null default 'online',
  add column if not exists registered_by uuid references auth.users(id) on delete set null,
  add column if not exists walk_in_name text,
  add column if not exists walk_in_mobile text,
  add column if not exists walk_in_age integer,
  add column if not exists walk_in_gender text,
  add column if not exists tracking_token text;

-- Enforce valid booking_source values and optional walk-in fields
alter table public.appointments
  drop constraint if exists chk_appointments_booking_source;
alter table public.appointments
  add constraint chk_appointments_booking_source
  check (booking_source in ('online', 'walk_in'));

alter table public.appointments
  drop constraint if exists chk_appointments_walk_in_age;
alter table public.appointments
  add constraint chk_appointments_walk_in_age
  check (walk_in_age is null or walk_in_age between 0 and 120);

alter table public.appointments
  drop constraint if exists chk_appointments_walk_in_gender;
alter table public.appointments
  add constraint chk_appointments_walk_in_gender
  check (
    walk_in_gender is null
    or walk_in_gender in ('male', 'female', 'other', 'prefer_not_to_say')
  );

-- Enforce strict separation: online rows require patient_id; walk-in rows have patient_id = NULL
alter table public.appointments
  drop constraint if exists chk_appointments_source_integrity;
alter table public.appointments
  add constraint chk_appointments_source_integrity
  check (
    (booking_source = 'online' and patient_id is not null)
    or (
      booking_source = 'walk_in'
      and patient_id is null
      and char_length(trim(coalesce(walk_in_name, ''))) >= 2
      and registered_by is not null
    )
  );

-- Unique unguessable QR tracking token
create unique index if not exists idx_appointments_tracking_token
  on public.appointments (tracking_token)
  where tracking_token is not null;

-- Clarify active duplicate-booking index applies strictly to registered online patients
drop index if exists public.idx_appointments_unique_active_booking;
create unique index idx_appointments_unique_active_booking
  on public.appointments (clinic_id, patient_id, appointment_date)
  where status in ('waiting', 'consulting', 'skipped')
    and patient_id is not null;

-- ---------------------------------------------------------------------------
-- 2. Internal helper: generate unique URL-safe tracking token
-- ---------------------------------------------------------------------------
create or replace function public._generate_unique_tracking_token()
returns text
language plpgsql
volatile
security definer
set search_path = public, extensions
as $$
declare
  v_token text;
  v_attempts int := 0;
begin
  loop
    v_attempts := v_attempts + 1;
    if v_attempts > 20 then
      raise exception 'Could not generate unique tracking token. Please retry.'
        using errcode = '53200';
    end if;

    v_token := encode(extensions.gen_random_bytes(16), 'hex');
    exit when not exists (
      select 1 from public.appointments where tracking_token = v_token
    );
  end loop;
  return v_token;
end;
$$;

revoke all on function public._generate_unique_tracking_token() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. RPC: register_walk_in_patient (Doctor / Authorized Staff)
-- Uses the EXACT same clinic FOR SHARE + queue_sessions FOR UPDATE locks as
-- book_appointment() so simultaneous online + walk-in registrations serialize
-- cleanly without duplicate queue numbers.
-- ---------------------------------------------------------------------------
create or replace function public.register_walk_in_patient(
  p_clinic_id uuid,
  p_full_name text,
  p_mobile_number text default null,
  p_age integer default null,
  p_gender text default null,
  p_notes text default null,
  p_track_base_url text default 'https://careseva.app/t'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
  v_active_count int;
  v_next_qnum int;
  v_token text;
  v_track_url text;
  v_appt public.appointments;
  v_clean_name text := trim(coalesce(p_full_name, ''));
  v_clean_mobile text := nullif(trim(coalesce(p_mobile_number, '')), '');
  v_clean_gender text := nullif(lower(trim(coalesce(p_gender, ''))), '');
  v_clean_notes text := nullif(trim(coalesce(p_notes, '')), '');
begin
  -- Authorization check (owning doctor / future clinic staff hook)
  v_clinic := public._assert_clinic_owner(p_clinic_id);

  if char_length(v_clean_name) < 2 then
    raise exception 'Please enter the patient''s full name (at least 2 characters).'
      using errcode = '22023';
  end if;

  if p_age is not null and (p_age < 0 or p_age > 120) then
    raise exception 'Age must be between 0 and 120.'
      using errcode = '22023';
  end if;

  if v_clean_gender is not null
     and v_clean_gender not in ('male', 'female', 'other', 'prefer_not_to_say') then
    raise exception 'Invalid gender value.'
      using errcode = '22023';
  end if;

  -- Lock clinic row consistently with book_appointment()
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id
  for share;

  if not v_clinic.is_open then
    raise exception 'Open the clinic before registering walk-in patients.'
      using errcode = '22023';
  end if;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  perform public._ensure_queue_session(p_clinic_id, v_today);

  -- CRITICAL: Serialize concurrent online + walk-in registrations
  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = v_today
  for update;

  if not v_session.is_accepting_bookings or not v_clinic.is_accepting_bookings then
    raise exception 'New registrations are currently paused. Resume bookings first.'
      using errcode = '22023';
  end if;

  select count(*) into v_active_count
  from public.appointments
  where queue_session_id = v_session.id
    and status <> 'cancelled';

  if v_active_count >= v_clinic.daily_patient_capacity then
    raise exception 'Today''s daily patient capacity (% patients) has been reached.', v_clinic.daily_patient_capacity
      using errcode = '22023';
  end if;

  v_next_qnum := v_session.last_issued_queue_number + 1;
  v_token := public._generate_unique_tracking_token();
  v_track_url := rtrim(coalesce(nullif(trim(p_track_base_url), ''), 'https://careseva.app/t'), '/') || '/' || v_token;

  update public.queue_sessions
  set last_issued_queue_number = v_next_qnum
  where id = v_session.id;

  insert into public.appointments (
    clinic_id,
    patient_id,
    queue_session_id,
    queue_number,
    appointment_date,
    booking_timestamp,
    status,
    booking_source,
    registered_by,
    walk_in_name,
    walk_in_mobile,
    walk_in_age,
    walk_in_gender,
    tracking_token,
    notes
  )
  values (
    p_clinic_id,
    null,
    v_session.id,
    v_next_qnum,
    v_today,
    now(),
    'waiting',
    'walk_in',
    v_uid,
    v_clean_name,
    v_clean_mobile,
    p_age,
    v_clean_gender,
    v_token,
    v_clean_notes
  )
  returning * into v_appt;

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata
  )
  values (
    p_clinic_id,
    v_session.id,
    v_appt.id,
    v_uid,
    'booked',
    jsonb_build_object(
      'queue_number', v_next_qnum,
      'booking_source', 'walk_in'
    )
  );

  v_session := public._recompute_session_aggregates(v_session.id);

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'clinic_id', v_clinic.id,
    'clinic_name', v_clinic.clinic_name,
    'clinic_code', v_clinic.clinic_code,
    'doctor_name', v_clinic.doctor_display_name,
    'patient_name', v_appt.walk_in_name,
    'mobile_number', coalesce(v_appt.walk_in_mobile, ''),
    'age', v_appt.walk_in_age,
    'gender', v_appt.walk_in_gender,
    'queue_number', v_appt.queue_number,
    'appointment_date', v_appt.appointment_date,
    'booking_source', v_appt.booking_source,
    'status', v_appt.status,
    'current_queue_number', v_session.current_queue_number,
    'waiting_count', v_session.waiting_count,
    'tracking_token', v_token,
    'tracking_url', v_track_url,
    'version', v_session.version
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. RPC: track_walk_in_by_token (Limited, zero-PII-leak ticket tracking)
-- Used when a patient scans a Walk-in Queue Ticket QR in CareSeva Patient.
-- Never returns other patients' personal data or private clinic notes.
-- ---------------------------------------------------------------------------
create or replace function public.track_walk_in_by_token(p_tracking_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := lower(trim(coalesce(p_tracking_token, '')));
  v_appt public.appointments;
  v_clinic public.clinics;
  v_session public.queue_sessions;
  v_has_other_consulting boolean := false;
  v_patients_ahead int := 0;
  v_est_wait int := 0;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  if v_token = '' then
    raise exception 'Invalid queue ticket code.' using errcode = '22023';
  end if;

  select * into v_appt
  from public.appointments
  where tracking_token = v_token
    and booking_source = 'walk_in';

  if not found then
    raise exception 'No walk-in queue ticket found for this QR code.'
      using errcode = 'P0002';
  end if;

  select * into v_clinic
  from public.clinics
  where id = v_appt.clinic_id;

  select * into v_session
  from public.queue_sessions
  where id = v_appt.queue_session_id;

  select (v_session.current_appointment_id is not null) into v_has_other_consulting;

  if v_appt.status = 'waiting' then
    select count(*) into v_patients_ahead
    from public.appointments
    where queue_session_id = v_session.id
      and status = 'waiting'
      and queue_number < v_appt.queue_number;

    if v_has_other_consulting and v_session.current_appointment_id <> v_appt.id then
      v_patients_ahead := v_patients_ahead + 1;
    end if;
    v_est_wait := v_patients_ahead * v_clinic.average_consultation_duration;
  else
    v_patients_ahead := 0;
    v_est_wait := 0;
  end if;

  -- Record clinic membership so authenticated user receives zero-PII queue_sessions Realtime updates
  insert into public.clinic_memberships (clinic_id, patient_id, joined_at, last_visited_at)
  values (v_clinic.id, v_uid, now(), now())
  on conflict (clinic_id, patient_id) do update set
    last_visited_at = now();

  return jsonb_build_object(
    'clinic_id', v_clinic.id,
    'clinic_name', v_clinic.clinic_name,
    'clinic_code', v_clinic.clinic_code,
    'doctor_name', v_clinic.doctor_display_name,
    'specialization', v_clinic.specialization,
    'queue_number', v_appt.queue_number,
    'appointment_date', v_appt.appointment_date,
    'booking_source', v_appt.booking_source,
    'status', v_appt.status,
    'current_queue_number', v_session.current_queue_number,
    'is_someone_consulting', v_has_other_consulting,
    'waiting_count', v_session.waiting_count,
    'is_clinic_open', v_session.is_clinic_open,
    'is_queue_paused', v_session.is_paused,
    'patients_ahead', v_patients_ahead,
    'estimated_wait_minutes', v_est_wait,
    'tracking_token', v_appt.tracking_token,
    'updated_at', v_session.updated_at
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Harden cancel_appointment for nullable patient_id (walk-ins)
-- ---------------------------------------------------------------------------
create or replace function public.cancel_appointment(
  p_appointment_id uuid,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_appt public.appointments;
  v_session public.queue_sessions;
  v_is_owner boolean;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select * into v_appt
  from public.appointments
  where id = p_appointment_id
  for update;

  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  v_is_owner := public.is_clinic_owner(v_appt.clinic_id, v_uid);

  -- Use IS DISTINCT FROM so walk-in rows (patient_id IS NULL) are rejected for non-owners
  if not v_is_owner and v_appt.patient_id is distinct from v_uid then
    raise exception 'You are not authorized to cancel this appointment.' using errcode = '42501';
  end if;

  if v_appt.status = 'completed' then
    raise exception 'Completed appointments cannot be cancelled.' using errcode = '22023';
  end if;

  if v_appt.status = 'cancelled' then
    return jsonb_build_object('appointment_id', v_appt.id, 'status', 'cancelled', 'already_cancelled', true);
  end if;

  if not v_is_owner and v_appt.status = 'consulting' then
    raise exception 'Your consultation has already started. Please inform the clinic staff.' using errcode = '22023';
  end if;

  select * into v_session
  from public.queue_sessions
  where id = v_appt.queue_session_id
  for update;

  update public.appointments
  set
    status = 'cancelled',
    cancelled_at = now(),
    cancellation_reason = nullif(trim(coalesce(p_reason, '')), ''),
    updated_at = now()
  where id = v_appt.id;

  insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
  values (
    v_appt.clinic_id,
    v_session.id,
    v_appt.id,
    v_uid,
    'cancelled',
    jsonb_build_object(
      'queue_number', v_appt.queue_number,
      'booking_source', v_appt.booking_source,
      'cancelled_by', case when v_is_owner then 'doctor' else 'patient' end
    )
  );

  v_session := public._recompute_session_aggregates(v_session.id);

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'queue_number', v_appt.queue_number,
    'status', 'cancelled',
    'version', v_session.version
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Update Doctor Read RPCs to LEFT JOIN profiles and expose booking_source
-- ---------------------------------------------------------------------------
create or replace function public.get_doctor_dashboard(
  p_clinic_id uuid,
  p_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_date date;
  v_session public.queue_sessions;
  v_total_booked int;
  v_active_booked int;
  v_current jsonb;
  v_next jsonb;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_date := coalesce(p_date, public._compute_clinic_today(v_clinic.timezone));
  v_session := public._ensure_queue_session(p_clinic_id, v_date);

  select
    count(*),
    count(*) filter (where status <> 'cancelled')
  into v_total_booked, v_active_booked
  from public.appointments
  where queue_session_id = v_session.id;

  select jsonb_build_object(
    'id', a.id,
    'queue_number', a.queue_number,
    'patient_id', a.patient_id,
    'patient_name', coalesce(a.walk_in_name, p.full_name, 'Patient'),
    'mobile_number', coalesce(a.walk_in_mobile, p.mobile_number, ''),
    'booking_source', a.booking_source,
    'walk_in_age', a.walk_in_age,
    'walk_in_gender', a.walk_in_gender,
    'tracking_token', a.tracking_token,
    'appointment_date', a.appointment_date,
    'booking_timestamp', a.booking_timestamp,
    'called_at', a.called_at,
    'status', a.status,
    'notes', a.notes
  ) into v_current
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id
    and a.status = 'consulting'
  limit 1;

  select jsonb_build_object(
    'id', a.id,
    'queue_number', a.queue_number,
    'patient_id', a.patient_id,
    'patient_name', coalesce(a.walk_in_name, p.full_name, 'Patient'),
    'mobile_number', coalesce(a.walk_in_mobile, p.mobile_number, ''),
    'booking_source', a.booking_source,
    'walk_in_age', a.walk_in_age,
    'walk_in_gender', a.walk_in_gender,
    'tracking_token', a.tracking_token,
    'appointment_date', a.appointment_date,
    'booking_timestamp', a.booking_timestamp,
    'status', a.status,
    'notes', a.notes
  ) into v_next
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id
    and a.status = 'waiting'
  order by a.queue_number asc
  limit 1;

  return jsonb_build_object(
    'clinic', to_jsonb(v_clinic),
    'session', to_jsonb(v_session),
    'session_date', v_date,
    'total_bookings_today', coalesce(v_total_booked, 0),
    'active_bookings_today', coalesce(v_active_booked, 0),
    'completed_count', v_session.completed_count,
    'waiting_count', v_session.waiting_count,
    'skipped_count', v_session.skipped_count,
    'cancelled_count', v_session.cancelled_count,
    'capacity_reached', (coalesce(v_active_booked, 0) >= v_clinic.daily_patient_capacity),
    'current_patient', v_current,
    'next_patient', v_next
  );
end;
$$;

create or replace function public.get_doctor_queue_list(
  p_clinic_id uuid,
  p_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_date date;
  v_session public.queue_sessions;
  v_rows jsonb;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_date := coalesce(p_date, public._compute_clinic_today(v_clinic.timezone));
  v_session := public._ensure_queue_session(p_clinic_id, v_date);

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'queue_number', a.queue_number,
        'patient_id', a.patient_id,
        'patient_name', coalesce(a.walk_in_name, p.full_name, 'Patient'),
        'mobile_number', coalesce(a.walk_in_mobile, p.mobile_number, ''),
        'booking_source', a.booking_source,
        'walk_in_age', a.walk_in_age,
        'walk_in_gender', a.walk_in_gender,
        'tracking_token', a.tracking_token,
        'appointment_date', a.appointment_date,
        'booking_timestamp', a.booking_timestamp,
        'called_at', a.called_at,
        'completed_at', a.completed_at,
        'skipped_at', a.skipped_at,
        'cancelled_at', a.cancelled_at,
        'status', a.status,
        'notes', a.notes,
        'cancellation_reason', a.cancellation_reason
      )
      order by a.queue_number asc
    ),
    '[]'::jsonb
  )
  into v_rows
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id;

  return jsonb_build_object(
    'session', to_jsonb(v_session),
    'entries', v_rows
  );
end;
$$;

create or replace function public.get_doctor_appointments(
  p_clinic_id uuid,
  p_filter text default 'today'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_today date;
  v_rows jsonb;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_today := public._compute_clinic_today(v_clinic.timezone);

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'queue_number', a.queue_number,
        'patient_id', a.patient_id,
        'patient_name', coalesce(a.walk_in_name, p.full_name, 'Patient'),
        'mobile_number', coalesce(a.walk_in_mobile, p.mobile_number, ''),
        'booking_source', a.booking_source,
        'walk_in_age', a.walk_in_age,
        'walk_in_gender', a.walk_in_gender,
        'tracking_token', a.tracking_token,
        'appointment_date', a.appointment_date,
        'booking_timestamp', a.booking_timestamp,
        'called_at', a.called_at,
        'completed_at', a.completed_at,
        'cancelled_at', a.cancelled_at,
        'status', a.status,
        'notes', a.notes,
        'cancellation_reason', a.cancellation_reason
      )
      order by a.appointment_date desc, a.queue_number asc
    ),
    '[]'::jsonb
  )
  into v_rows
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.clinic_id = p_clinic_id
    and (
      case lower(coalesce(p_filter, 'today'))
        when 'today' then a.appointment_date = v_today
        when 'upcoming' then a.appointment_date >= v_today and a.status in ('waiting', 'consulting', 'skipped')
        when 'completed' then a.status = 'completed'
        when 'cancelled' then a.status = 'cancelled'
        else true
      end
    );

  return v_rows;
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Grants
-- ---------------------------------------------------------------------------
grant execute on function public.register_walk_in_patient(uuid, text, text, integer, text, text, text) to authenticated;
grant execute on function public.track_walk_in_by_token(text) to authenticated;
