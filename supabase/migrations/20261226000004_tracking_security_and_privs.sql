-- CareSeva Lite — Migration 009: Tracking Token Hashing/Expiry/Revocation,
-- Rate Limiting, Unified Idempotent Booking RPCs, Account Deletion & Privilege Lock-Down

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- 1. Tracking token hashing, expiry, and revocation columns
-- ---------------------------------------------------------------------------
alter table public.appointments
  add column if not exists tracking_token_hash text,
  add column if not exists tracking_token_expires_at timestamptz,
  add column if not exists tracking_token_revoked_at timestamptz;

-- Migrate any existing plaintext tracking tokens to SHA-256 hashes and wipe plaintext
update public.appointments
set
  tracking_token_hash = encode(extensions.digest(lower(tracking_token), 'sha256'), 'hex'),
  tracking_token_expires_at = coalesce(tracking_token_expires_at, created_at + interval '24 hours'),
  tracking_token = null
where tracking_token is not null
  and tracking_token_hash is null;

create unique index if not exists idx_appointments_tracking_token_hash
  on public.appointments (tracking_token_hash)
  where tracking_token_hash is not null;

-- ---------------------------------------------------------------------------
-- 2. Sliding-window DB rate limiting helper (protects lookup & tracking RPCs)
-- ---------------------------------------------------------------------------
create table if not exists public.rpc_rate_limits (
  bucket text not null,
  window_start timestamptz not null,
  hit_count integer not null default 1,
  primary key (bucket, window_start)
);

alter table public.rpc_rate_limits enable row level security;
revoke all on public.rpc_rate_limits from public, anon, authenticated;

create or replace function public._check_rate_limit(
  p_bucket text,
  p_max_hits integer,
  p_window_seconds integer
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_window timestamptz := to_timestamp(
    floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds
  );
  v_hits integer;
begin
  insert into public.rpc_rate_limits (bucket, window_start, hit_count)
  values (p_bucket, v_window, 1)
  on conflict (bucket, window_start) do update
    set hit_count = rpc_rate_limits.hit_count + 1
  returning hit_count into v_hits;

  if v_hits > p_max_hits then
    raise exception 'Too many requests. Please wait a minute and try again.'
      using errcode = '42901';
  end if;
end;
$$;

revoke all on function public._check_rate_limit(text, integer, integer) from public, anon, authenticated;

create or replace function public._hash_tracking_token(p_token text)
returns text
language sql
immutable
security definer
set search_path = extensions
as $$
  select encode(extensions.digest(lower(trim(p_token)), 'sha256'), 'hex');
$$;

revoke all on function public._hash_tracking_token(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Unified idempotent book_appointment RPC (uses _allocate_next_queue_slot)
-- ---------------------------------------------------------------------------
drop function if exists public.book_appointment(uuid, text);
create or replace function public.book_appointment(
  p_clinic_id uuid,
  p_notes text default null,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_idem text := nullif(trim(coalesce(p_idempotency_key, '')), '');
  v_existing jsonb;
  v_profile public.profiles;
  v_slot record;
  v_appt public.appointments;
  v_session public.queue_sessions;
  v_patients_ahead int;
  v_est_wait int;
  v_response jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  -- Replay previous response on network retry with same idempotency key
  if v_idem is not null then
    select response_json into v_existing
    from public.idempotency_keys
    where actor_id = v_uid
      and operation = 'book_appointment'
      and idempotency_key = v_idem;
    if found then
      return v_existing;
    end if;
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then
    raise exception 'Please complete your patient profile before booking.' using errcode = 'P0002';
  end if;

  select * into v_slot from public._allocate_next_queue_slot(p_clinic_id, v_uid);

  insert into public.clinic_memberships (clinic_id, patient_id, joined_at, last_visited_at)
  values (p_clinic_id, v_uid, now(), now())
  on conflict (clinic_id, patient_id) do update set
    last_visited_at = now();

  insert into public.appointments (
    clinic_id,
    patient_id,
    queue_session_id,
    queue_number,
    appointment_date,
    booking_timestamp,
    status,
    booking_source,
    notes
  )
  values (
    v_slot.clinic_id,
    v_uid,
    v_slot.session_id,
    v_slot.next_queue_number,
    v_slot.session_date,
    now(),
    'waiting',
    'online',
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_appt;

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, new_status, metadata
  )
  values (
    v_slot.clinic_id, v_slot.session_id, v_appt.id, v_uid, 'patient',
    'booked', 'waiting',
    jsonb_build_object('queue_number', v_slot.next_queue_number, 'booking_source', 'online')
  );

  v_session := public._recompute_session_aggregates(v_slot.session_id);

  select count(*) into v_patients_ahead
  from public.appointments
  where queue_session_id = v_session.id
    and status = 'waiting'
    and queue_number < v_appt.queue_number;

  if v_session.current_appointment_id is not null then
    v_patients_ahead := v_patients_ahead + 1;
  end if;

  v_est_wait := v_patients_ahead * v_slot.average_consultation_duration;

  v_response := jsonb_build_object(
    'appointment_id', v_appt.id,
    'clinic_id', v_slot.clinic_id,
    'clinic_name', v_slot.clinic_name,
    'clinic_code', v_slot.clinic_code,
    'doctor_name', v_slot.doctor_display_name,
    'patient_name', v_profile.full_name,
    'queue_number', v_appt.queue_number,
    'appointment_date', v_appt.appointment_date,
    'current_queue_number', v_session.current_queue_number,
    'patients_ahead', v_patients_ahead,
    'estimated_wait_minutes', v_est_wait,
    'status', v_appt.status,
    'version', v_session.version
  );

  if v_idem is not null then
    insert into public.idempotency_keys (actor_id, operation, idempotency_key, response_json)
    values (v_uid, 'book_appointment', v_idem, v_response)
    on conflict (actor_id, operation, idempotency_key) do nothing;
  end if;

  return v_response;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Unified idempotent register_walk_in_patient RPC (hashed token + expiry)
-- ---------------------------------------------------------------------------
drop function if exists public.register_walk_in_patient(uuid, text, text, integer, text, text, text);
create or replace function public.register_walk_in_patient(
  p_clinic_id uuid,
  p_full_name text,
  p_mobile_number text default null,
  p_age integer default null,
  p_gender text default null,
  p_notes text default null,
  p_track_base_url text default 'https://careseva.app/t',
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ctx record;
  v_idem text := nullif(trim(coalesce(p_idempotency_key, '')), '');
  v_existing jsonb;
  v_slot record;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz := now() + interval '24 hours';
  v_track_url text;
  v_appt public.appointments;
  v_session public.queue_sessions;
  v_clean_name text := trim(coalesce(p_full_name, ''));
  v_clean_mobile text := nullif(trim(coalesce(p_mobile_number, '')), '');
  v_clean_gender text := nullif(lower(trim(coalesce(p_gender, ''))), '');
  v_clean_notes text := nullif(trim(coalesce(p_notes, '')), '');
  v_response jsonb;
begin
  select * into v_ctx from public._assert_clinic_role(
    p_clinic_id, array['owner', 'doctor', 'receptionist']
  );

  if v_idem is not null then
    select response_json into v_existing
    from public.idempotency_keys
    where actor_id = v_uid
      and operation = 'register_walk_in_patient'
      and idempotency_key = v_idem;
    if found then
      return v_existing;
    end if;
  end if;

  if char_length(v_clean_name) < 2 then
    raise exception 'Please enter the patient''s full name (at least 2 characters).'
      using errcode = '22023';
  end if;

  if p_age is not null and (p_age < 0 or p_age > 120) then
    raise exception 'Age must be between 0 and 120.' using errcode = '22023';
  end if;

  if v_clean_gender is not null
     and v_clean_gender not in ('male', 'female', 'other', 'prefer_not_to_say') then
    raise exception 'Invalid gender value.' using errcode = '22023';
  end if;

  select * into v_slot from public._allocate_next_queue_slot(p_clinic_id, null);

  v_raw_token := encode(extensions.gen_random_bytes(16), 'hex');
  v_token_hash := public._hash_tracking_token(v_raw_token);
  v_track_url := rtrim(coalesce(nullif(trim(p_track_base_url), ''), 'https://careseva.app/t'), '/') || '/' || v_raw_token;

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
    tracking_token_hash,
    tracking_token_expires_at,
    notes
  )
  values (
    v_slot.clinic_id,
    null,
    v_slot.session_id,
    v_slot.next_queue_number,
    v_slot.session_date,
    now(),
    'waiting',
    'walk_in',
    v_uid,
    v_clean_name,
    v_clean_mobile,
    p_age,
    v_clean_gender,
    null, -- never persist plaintext tracking token
    v_token_hash,
    v_expires_at,
    v_clean_notes
  )
  returning * into v_appt;

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, new_status, metadata
  )
  values (
    v_slot.clinic_id, v_slot.session_id, v_appt.id, v_uid, v_ctx.actor_role,
    'booked', 'waiting',
    jsonb_build_object('queue_number', v_slot.next_queue_number, 'booking_source', 'walk_in')
  );

  v_session := public._recompute_session_aggregates(v_slot.session_id);

  -- Plaintext tracking token/url returned ONCE to clinic staff for ticket QR display
  v_response := jsonb_build_object(
    'appointment_id', v_appt.id,
    'clinic_id', v_slot.clinic_id,
    'clinic_name', v_slot.clinic_name,
    'clinic_code', v_slot.clinic_code,
    'doctor_name', v_slot.doctor_display_name,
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
    'tracking_token', v_raw_token,
    'tracking_url', v_track_url,
    'tracking_token_expires_at', v_expires_at,
    'version', v_session.version
  );

  if v_idem is not null then
    insert into public.idempotency_keys (actor_id, operation, idempotency_key, response_json)
    values (v_uid, 'register_walk_in_patient', v_idem, v_response)
    on conflict (actor_id, operation, idempotency_key) do nothing;
  end if;

  return v_response;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Token Revocation / Rotation & Rate-Limited Hashed Tracking Lookup
-- ---------------------------------------------------------------------------
create or replace function public.revoke_walk_in_tracking_token(p_appointment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_appt public.appointments;
  v_ctx record;
begin
  select * into v_appt from public.appointments where id = p_appointment_id;
  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  select * into v_ctx from public._assert_clinic_role(
    v_appt.clinic_id, array['owner', 'doctor', 'receptionist']
  );

  if v_appt.booking_source <> 'walk_in' then
    raise exception 'Only walk-in tracking tokens can be revoked.' using errcode = '22023';
  end if;

  update public.appointments
  set
    tracking_token = null,
    tracking_token_revoked_at = now(),
    updated_at = now()
  where id = p_appointment_id;

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, metadata
  )
  values (
    v_appt.clinic_id, v_appt.queue_session_id, v_appt.id, auth.uid(), v_ctx.actor_role,
    'cancelled', jsonb_build_object('action', 'tracking_token_revoked')
  );

  return jsonb_build_object('appointment_id', p_appointment_id, 'revoked', true);
end;
$$;

create or replace function public.rotate_walk_in_tracking_token(
  p_appointment_id uuid,
  p_track_base_url text default 'https://careseva.app/t'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_appt public.appointments;
  v_ctx record;
  v_clinic public.clinics;
  v_session public.queue_sessions;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz := now() + interval '24 hours';
  v_track_url text;
begin
  select * into v_appt from public.appointments where id = p_appointment_id for update;
  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  select * into v_ctx from public._assert_clinic_role(
    v_appt.clinic_id, array['owner', 'doctor', 'receptionist']
  );
  v_clinic := v_ctx.clinic;

  if v_appt.booking_source <> 'walk_in' then
    raise exception 'Only walk-in appointments have tracking tickets.' using errcode = '22023';
  end if;

  v_raw_token := encode(extensions.gen_random_bytes(16), 'hex');
  v_token_hash := public._hash_tracking_token(v_raw_token);
  v_track_url := rtrim(coalesce(nullif(trim(p_track_base_url), ''), 'https://careseva.app/t'), '/') || '/' || v_raw_token;

  update public.appointments
  set
    tracking_token = null,
    tracking_token_hash = v_token_hash,
    tracking_token_expires_at = v_expires_at,
    tracking_token_revoked_at = null,
    updated_at = now()
  where id = p_appointment_id;

  select * into v_session from public.queue_sessions where id = v_appt.queue_session_id;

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
    'current_queue_number', coalesce(v_session.current_queue_number, 0),
    'waiting_count', coalesce(v_session.waiting_count, 0),
    'tracking_token', v_raw_token,
    'tracking_url', v_track_url,
    'tracking_token_expires_at', v_expires_at
  );
end;
$$;

create or replace function public.track_walk_in_by_token(p_tracking_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_raw text := lower(trim(coalesce(p_tracking_token, '')));
  v_hash text;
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

  -- Sliding-window rate limit: 30 lookups per minute per authenticated user
  perform public._check_rate_limit('track_token:' || v_uid::text, 30, 60);

  if v_raw !~ '^[a-f0-9]{32}$' then
    raise exception 'Invalid queue ticket QR code.' using errcode = '22023';
  end if;

  v_hash := public._hash_tracking_token(v_raw);

  select * into v_appt
  from public.appointments
  where tracking_token_hash = v_hash
    and booking_source = 'walk_in';

  if not found then
    raise exception 'Queue ticket not found. Check the QR code and try again.'
      using errcode = 'P0002';
  end if;

  if v_appt.tracking_token_revoked_at is not null then
    raise exception 'This queue tracking ticket has been revoked by the clinic.'
      using errcode = '22023';
  end if;

  if v_appt.tracking_token_expires_at is not null
     and v_appt.tracking_token_expires_at < now() then
    raise exception 'This queue tracking ticket has expired.'
      using errcode = '22023';
  end if;

  select * into v_clinic from public.clinics where id = v_appt.clinic_id;
  select * into v_session from public.queue_sessions where id = v_appt.queue_session_id;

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

  insert into public.clinic_memberships (clinic_id, patient_id, joined_at, last_visited_at)
  values (v_clinic.id, v_uid, now(), now())
  on conflict (clinic_id, patient_id) do update set
    last_visited_at = now();

  -- Strictly limited response: NO mobile_number, NO notes, NO patient/staff UUIDs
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
    'tracking_token', v_raw,
    'expires_at', v_appt.tracking_token_expires_at,
    'updated_at', v_session.updated_at
  );
end;
$$;

-- Add rate limiting to clinic lookup RPC
create or replace function public.lookup_clinic_by_code(p_clinic_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_code text := upper(trim(coalesce(p_clinic_code, '')));
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
  v_active_count int;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  perform public._check_rate_limit('lookup_clinic:' || v_uid::text, 20, 60);

  if v_code = '' then
    raise exception 'Please enter a valid Clinic ID.' using errcode = '22023';
  end if;

  select * into v_clinic
  from public.clinics
  where upper(clinic_code) = v_code;

  if not found then
    raise exception 'No clinic found with ID "%". Please check and try again.', v_code
      using errcode = 'P0002';
  end if;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  select * into v_session
  from public.queue_sessions
  where clinic_id = v_clinic.id and session_date = v_today;

  select count(*) into v_active_count
  from public.appointments
  where clinic_id = v_clinic.id
    and appointment_date = v_today
    and status <> 'cancelled';

  return jsonb_build_object(
    'id', v_clinic.id,
    'clinic_name', v_clinic.clinic_name,
    'clinic_code', v_clinic.clinic_code,
    'doctor_display_name', v_clinic.doctor_display_name,
    'specialization', v_clinic.specialization,
    'clinic_address', v_clinic.clinic_address,
    'city', v_clinic.city,
    'state', v_clinic.state,
    'pincode', v_clinic.pincode,
    'contact_number', v_clinic.contact_number,
    'consultation_start_time', v_clinic.consultation_start_time,
    'consultation_end_time', v_clinic.consultation_end_time,
    'working_days', v_clinic.working_days,
    'average_consultation_duration', v_clinic.average_consultation_duration,
    'daily_patient_capacity', v_clinic.daily_patient_capacity,
    'is_open', v_clinic.is_open,
    'is_queue_paused', coalesce(v_session.is_paused, v_clinic.is_queue_paused),
    'is_accepting_bookings', coalesce(v_session.is_accepting_bookings, v_clinic.is_accepting_bookings),
    'current_queue_number', coalesce(v_session.current_queue_number, 0),
    'waiting_count', coalesce(v_session.waiting_count, 0),
    'capacity_reached', (coalesce(v_active_count, 0) >= v_clinic.daily_patient_capacity),
    'share_url', v_clinic.share_url
  );
end;
$$;

-- Update Doctor read RPCs to enforce staff RBAC and expose ticket status without plaintext tokens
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
  v_ctx record;
  v_clinic public.clinics;
  v_date date;
  v_session public.queue_sessions;
  v_total_booked int;
  v_active_booked int;
  v_current jsonb;
  v_next jsonb;
begin
  select * into v_ctx from public._assert_clinic_role(
    p_clinic_id, array['owner', 'doctor', 'receptionist']
  );
  v_clinic := v_ctx.clinic;
  v_date := coalesce(p_date, public._compute_clinic_today(v_clinic.timezone));
  v_session := public._ensure_queue_session(p_clinic_id, v_date);

  select count(*), count(*) filter (where status <> 'cancelled')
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
    'has_active_tracking_token', (
      a.tracking_token_hash is not null
      and a.tracking_token_revoked_at is null
      and (a.tracking_token_expires_at is null or a.tracking_token_expires_at > now())
    ),
    'appointment_date', a.appointment_date,
    'booking_timestamp', a.booking_timestamp,
    'called_at', a.called_at,
    'status', a.status,
    'notes', a.notes
  ) into v_current
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id and a.status = 'consulting'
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
    'has_active_tracking_token', (
      a.tracking_token_hash is not null
      and a.tracking_token_revoked_at is null
      and (a.tracking_token_expires_at is null or a.tracking_token_expires_at > now())
    ),
    'appointment_date', a.appointment_date,
    'booking_timestamp', a.booking_timestamp,
    'status', a.status,
    'notes', a.notes
  ) into v_next
  from public.appointments a
  left join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id and a.status = 'waiting'
  order by a.queue_number asc
  limit 1;

  return jsonb_build_object(
    'clinic', to_jsonb(v_clinic),
    'session', to_jsonb(v_session),
    'my_role', v_ctx.actor_role,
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
  v_ctx record;
  v_clinic public.clinics;
  v_date date;
  v_session public.queue_sessions;
  v_rows jsonb;
begin
  select * into v_ctx from public._assert_clinic_role(
    p_clinic_id, array['owner', 'doctor', 'receptionist']
  );
  v_clinic := v_ctx.clinic;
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
        'has_active_tracking_token', (
          a.tracking_token_hash is not null
          and a.tracking_token_revoked_at is null
          and (a.tracking_token_expires_at is null or a.tracking_token_expires_at > now())
        ),
        'tracking_token_expires_at', a.tracking_token_expires_at,
        'tracking_token_revoked_at', a.tracking_token_revoked_at,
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
    'my_role', v_ctx.actor_role,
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
  v_ctx record;
  v_clinic public.clinics;
  v_today date;
  v_rows jsonb;
begin
  select * into v_ctx from public._assert_clinic_role(
    p_clinic_id, array['owner', 'doctor', 'receptionist']
  );
  v_clinic := v_ctx.clinic;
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
        'has_active_tracking_token', (
          a.tracking_token_hash is not null
          and a.tracking_token_revoked_at is null
          and (a.tracking_token_expires_at is null or a.tracking_token_expires_at > now())
        ),
        'tracking_token_expires_at', a.tracking_token_expires_at,
        'tracking_token_revoked_at', a.tracking_token_revoked_at,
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
-- 6. Play Store compliance: Account anonymization / deactivation RPC
-- (Hard deletion of auth.users row should run via trusted Edge Function using
--  service role after this RPC clears PII and clinic memberships.)
-- ---------------------------------------------------------------------------
create or replace function public.delete_my_account()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_open_owned int;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select count(*) into v_open_owned
  from public.clinics c
  join public.clinic_staff cs on cs.clinic_id = c.id
  where cs.user_id = v_uid
    and cs.role = 'owner'
    and cs.is_active = true
    and c.is_open = true;

  if v_open_owned > 0 then
    raise exception 'Please close your open clinic(s) before deleting your account.'
      using errcode = '22023';
  end if;

  delete from public.clinic_memberships where patient_id = v_uid;
  delete from public.idempotency_keys where actor_id = v_uid;

  update public.clinic_staff
  set is_active = false, updated_at = now()
  where user_id = v_uid and role <> 'owner';

  update public.profiles
  set
    full_name = 'Deleted User',
    mobile_number = 'deleted_' || replace(v_uid::text, '-', ''),
    email = null,
    gender = null,
    date_of_birth = null,
    avatar_url = null,
    updated_at = now()
  where id = v_uid;

  return jsonb_build_object(
    'anonymized', true,
    'note', 'Personal profile cleared and memberships removed. Sign out completes session closure.'
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Defense-in-depth: REVOKE EXECUTE from PUBLIC & anon on ALL client RPCs,
--    then grant EXECUTE strictly to authenticated.
-- ---------------------------------------------------------------------------
do $$
declare
  v_sig text;
  v_public_rpcs constant text[] := array[
    'public.upsert_doctor_profile(text, text, text, text, text, text, text)',
    'public.upsert_patient_profile(text, text, text, date)',
    'public.create_clinic(text, text, text, text, text, text, text, text, time, time, text[], integer, integer, text)',
    'public.update_clinic_settings(uuid, text, text, text, text, text, text, text, text, time, time, text[], integer, integer)',
    'public.set_clinic_open_status(uuid, boolean)',
    'public.set_queue_paused(uuid, boolean)',
    'public.set_bookings_accepting(uuid, boolean)',
    'public.doctor_call_next_patient(uuid, boolean, bigint)',
    'public.doctor_complete_current_patient(uuid, uuid)',
    'public.doctor_skip_patient(uuid, uuid)',
    'public.doctor_recall_patient(uuid, uuid, boolean)',
    'public.cancel_appointment(uuid, text)',
    'public.get_doctor_clinics()',
    'public.get_doctor_dashboard(uuid, date)',
    'public.get_doctor_queue_list(uuid, date)',
    'public.get_doctor_appointments(uuid, text)',
    'public.lookup_clinic_by_code(text)',
    'public.join_clinic(text)',
    'public.get_joined_clinics()',
    'public.get_clinic_sanctuary_state(uuid, date)',
    'public.book_appointment(uuid, text, text)',
    'public.get_patient_appointments(text)',
    'public.register_walk_in_patient(uuid, text, text, integer, text, text, text, text)',
    'public.track_walk_in_by_token(text)',
    'public.revoke_walk_in_tracking_token(uuid)',
    'public.rotate_walk_in_tracking_token(uuid, text)',
    'public.list_clinic_staff(uuid)',
    'public.add_clinic_staff_by_mobile(uuid, text, text)',
    'public.remove_clinic_staff(uuid, uuid)',
    'public.admin_get_platform_stats()',
    'public.delete_my_account()'
  ];
begin
  foreach v_sig in array v_public_rpcs loop
    execute format('revoke all on function %s from public, anon', v_sig);
    execute format('grant execute on function %s to authenticated', v_sig);
  end loop;
end;
$$;
