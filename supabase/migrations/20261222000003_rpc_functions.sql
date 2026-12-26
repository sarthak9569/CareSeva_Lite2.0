-- CareSeva Lite — Migration 003: Transactional RPC Functions
-- All queue mutations and privacy-scoped reads execute inside SECURITY DEFINER
-- functions with explicit auth.uid() checks and row-level locks.

-- ---------------------------------------------------------------------------
-- Internal helpers (NOT exposed to clients)
-- ---------------------------------------------------------------------------
create or replace function public._compute_clinic_today(p_timezone text)
returns date
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_tz text := coalesce(nullif(trim(p_timezone), ''), 'Asia/Kolkata');
begin
  return (now() at time zone v_tz)::date;
exception
  when invalid_parameter_value then
    return (now() at time zone 'Asia/Kolkata')::date;
end;
$$;

create or replace function public._generate_unique_clinic_code()
returns text
language plpgsql
volatile
security definer
set search_path = public, extensions
as $$
declare
  v_alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'; -- 32 unambiguous chars
  v_bytes bytea;
  v_code text;
  v_i int;
  v_attempts int := 0;
begin
  loop
    v_attempts := v_attempts + 1;
    if v_attempts > 40 then
      raise exception 'Could not generate a unique clinic code. Please retry.'
        using errcode = '53200';
    end if;

    v_bytes := extensions.gen_random_bytes(6);
    v_code := 'CS-';
    for v_i in 0..5 loop
      v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, v_i) % 32) + 1, 1);
    end loop;

    exit when not exists (
      select 1 from public.clinics where clinic_code = v_code
    );
  end loop;
  return v_code;
end;
$$;

create or replace function public._ensure_queue_session(p_clinic_id uuid, p_date date)
returns public.queue_sessions
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
  v_session public.queue_sessions;
begin
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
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
    v_clinic.is_open,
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

create or replace function public._recompute_session_aggregates(p_session_id uuid)
returns public.queue_sessions
language plpgsql
security definer
set search_path = public
as $$
declare
  v_waiting int;
  v_completed int;
  v_skipped int;
  v_cancelled int;
  v_current_appt uuid;
  v_current_qnum int;
  v_session public.queue_sessions;
begin
  select
    count(*) filter (where status = 'waiting'),
    count(*) filter (where status = 'completed'),
    count(*) filter (where status = 'skipped'),
    count(*) filter (where status = 'cancelled')
  into v_waiting, v_completed, v_skipped, v_cancelled
  from public.appointments
  where queue_session_id = p_session_id;

  select id, queue_number
  into v_current_appt, v_current_qnum
  from public.appointments
  where queue_session_id = p_session_id
    and status = 'consulting'
  limit 1;

  update public.queue_sessions
  set
    waiting_count = coalesce(v_waiting, 0),
    completed_count = coalesce(v_completed, 0),
    skipped_count = coalesce(v_skipped, 0),
    cancelled_count = coalesce(v_cancelled, 0),
    current_appointment_id = v_current_appt,
    current_queue_number = coalesce(v_current_qnum, current_queue_number),
    version = version + 1,
    updated_at = now()
  where id = p_session_id
  returning * into v_session;

  return v_session;
end;
$$;

create or replace function public._assert_clinic_owner(p_clinic_id uuid)
returns public.clinics
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_clinic public.clinics;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select c.* into v_clinic
  from public.clinics c
  join public.doctors d on d.id = c.doctor_id
  where c.id = p_clinic_id
    and d.user_id = v_uid;

  if not found then
    raise exception 'You are not authorized to manage this clinic.' using errcode = '42501';
  end if;

  return v_clinic;
end;
$$;

revoke all on function public._compute_clinic_today(text) from public, anon, authenticated;
revoke all on function public._generate_unique_clinic_code() from public, anon, authenticated;
revoke all on function public._ensure_queue_session(uuid, date) from public, anon, authenticated;
revoke all on function public._recompute_session_aggregates(uuid) from public, anon, authenticated;
revoke all on function public._assert_clinic_owner(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Profile & Onboarding RPCs
-- ---------------------------------------------------------------------------
create or replace function public.upsert_doctor_profile(
  p_full_name text,
  p_mobile_number text,
  p_specialization text,
  p_qualification text default null,
  p_email text default null,
  p_registration_number text default null,
  p_profile_image text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing_role text;
  v_profile public.profiles;
  v_doctor public.doctors;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select role into v_existing_role from public.profiles where id = v_uid;
  if v_existing_role is not null and v_existing_role <> 'doctor' then
    raise exception 'This mobile number is already registered as a patient account.'
      using errcode = '22023';
  end if;

  insert into public.profiles (id, full_name, mobile_number, email, role, avatar_url)
  values (
    v_uid,
    trim(p_full_name),
    trim(p_mobile_number),
    nullif(trim(coalesce(p_email, '')), ''),
    'doctor',
    nullif(trim(coalesce(p_profile_image, '')), '')
  )
  on conflict (id) do update set
    full_name = excluded.full_name,
    email = coalesce(excluded.email, profiles.email),
    avatar_url = coalesce(excluded.avatar_url, profiles.avatar_url),
    updated_at = now()
  returning * into v_profile;

  insert into public.doctors (user_id, specialization, qualification, registration_number, profile_image)
  values (
    v_uid,
    trim(p_specialization),
    nullif(trim(coalesce(p_qualification, '')), ''),
    nullif(trim(coalesce(p_registration_number, '')), ''),
    nullif(trim(coalesce(p_profile_image, '')), '')
  )
  on conflict (user_id) do update set
    specialization = excluded.specialization,
    qualification = excluded.qualification,
    registration_number = excluded.registration_number,
    profile_image = coalesce(excluded.profile_image, doctors.profile_image),
    updated_at = now()
  returning * into v_doctor;

  return jsonb_build_object(
    'profile', to_jsonb(v_profile),
    'doctor', to_jsonb(v_doctor)
  );
end;
$$;

create or replace function public.upsert_patient_profile(
  p_full_name text,
  p_mobile_number text,
  p_gender text default null,
  p_date_of_birth date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing_role text;
  v_profile public.profiles;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select role into v_existing_role from public.profiles where id = v_uid;
  if v_existing_role is not null and v_existing_role <> 'patient' then
    raise exception 'This mobile number is already registered as a doctor account.'
      using errcode = '22023';
  end if;

  insert into public.profiles (id, full_name, mobile_number, role, gender, date_of_birth)
  values (
    v_uid,
    trim(p_full_name),
    trim(p_mobile_number),
    'patient',
    nullif(trim(coalesce(p_gender, '')), ''),
    p_date_of_birth
  )
  on conflict (id) do update set
    full_name = excluded.full_name,
    gender = excluded.gender,
    date_of_birth = excluded.date_of_birth,
    updated_at = now()
  returning * into v_profile;

  return to_jsonb(v_profile);
end;
$$;

-- ---------------------------------------------------------------------------
-- Clinic Creation & Settings RPCs (Doctor)
-- ---------------------------------------------------------------------------
create or replace function public.create_clinic(
  p_clinic_name text,
  p_doctor_display_name text,
  p_specialization text,
  p_clinic_address text,
  p_city text,
  p_state text,
  p_pincode text,
  p_contact_number text,
  p_consultation_start_time time,
  p_consultation_end_time time,
  p_working_days text[],
  p_average_consultation_duration integer,
  p_daily_patient_capacity integer,
  p_share_base_url text default 'https://careseva.app/c'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_doctor public.doctors;
  v_code text;
  v_share_url text;
  v_clinic public.clinics;
  v_today date;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select * into v_doctor from public.doctors where user_id = v_uid;
  if not found then
    raise exception 'Please complete your doctor profile before creating a clinic.'
      using errcode = 'P0002';
  end if;

  v_code := public._generate_unique_clinic_code();
  v_share_url := rtrim(coalesce(nullif(trim(p_share_base_url), ''), 'https://careseva.app/c'), '/') || '/' || v_code;

  insert into public.clinics (
    doctor_id,
    clinic_name,
    clinic_code,
    doctor_display_name,
    specialization,
    clinic_address,
    city,
    state,
    pincode,
    contact_number,
    consultation_start_time,
    consultation_end_time,
    working_days,
    average_consultation_duration,
    daily_patient_capacity,
    is_open,
    is_queue_paused,
    is_accepting_bookings,
    share_url
  )
  values (
    v_doctor.id,
    trim(p_clinic_name),
    v_code,
    trim(p_doctor_display_name),
    trim(p_specialization),
    trim(p_clinic_address),
    trim(p_city),
    trim(p_state),
    trim(p_pincode),
    trim(p_contact_number),
    p_consultation_start_time,
    p_consultation_end_time,
    p_working_days,
    p_average_consultation_duration,
    p_daily_patient_capacity,
    false,
    false,
    true,
    v_share_url
  )
  returning * into v_clinic;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  perform public._ensure_queue_session(v_clinic.id, v_today);

  return to_jsonb(v_clinic);
end;
$$;

create or replace function public.update_clinic_settings(
  p_clinic_id uuid,
  p_clinic_name text,
  p_doctor_display_name text,
  p_specialization text,
  p_clinic_address text,
  p_city text,
  p_state text,
  p_pincode text,
  p_contact_number text,
  p_consultation_start_time time,
  p_consultation_end_time time,
  p_working_days text[],
  p_average_consultation_duration integer,
  p_daily_patient_capacity integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clinic public.clinics;
begin
  perform public._assert_clinic_owner(p_clinic_id);

  update public.clinics
  set
    clinic_name = trim(p_clinic_name),
    doctor_display_name = trim(p_doctor_display_name),
    specialization = trim(p_specialization),
    clinic_address = trim(p_clinic_address),
    city = trim(p_city),
    state = trim(p_state),
    pincode = trim(p_pincode),
    contact_number = trim(p_contact_number),
    consultation_start_time = p_consultation_start_time,
    consultation_end_time = p_consultation_end_time,
    working_days = p_working_days,
    average_consultation_duration = p_average_consultation_duration,
    daily_patient_capacity = p_daily_patient_capacity,
    updated_at = now()
  where id = p_clinic_id
  returning * into v_clinic;

  return to_jsonb(v_clinic);
end;
$$;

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
  set is_open = p_is_open, updated_at = now()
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
    'version', v_session.version
  );
end;
$$;

create or replace function public.set_queue_paused(
  p_clinic_id uuid,
  p_is_paused boolean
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
  set is_queue_paused = p_is_paused, updated_at = now()
  where id = p_clinic_id
  returning * into v_clinic;

  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  update public.queue_sessions
  set
    is_paused = p_is_paused,
    version = version + 1,
    updated_at = now()
  where id = v_session.id
  returning * into v_session;

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    case when p_is_paused then 'paused' else 'resumed' end
  );

  return jsonb_build_object(
    'is_paused', v_session.is_paused,
    'session_id', v_session.id,
    'version', v_session.version
  );
end;
$$;

create or replace function public.set_bookings_accepting(
  p_clinic_id uuid,
  p_accepting boolean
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
  set is_accepting_bookings = p_accepting, updated_at = now()
  where id = p_clinic_id
  returning * into v_clinic;

  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  update public.queue_sessions
  set
    is_accepting_bookings = p_accepting,
    version = version + 1,
    updated_at = now()
  where id = v_session.id
  returning * into v_session;

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    case when p_accepting then 'bookings_resumed' else 'bookings_paused' end
  );

  return jsonb_build_object(
    'is_accepting_bookings', v_session.is_accepting_bookings,
    'session_id', v_session.id,
    'version', v_session.version
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Queue Transition RPCs (Transactional, Row-Locked)
-- ---------------------------------------------------------------------------
create or replace function public.doctor_call_next_patient(
  p_clinic_id uuid,
  p_complete_current boolean default true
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
  v_current public.appointments;
  v_next public.appointments;
  v_completed_id uuid := null;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_today := public._compute_clinic_today(v_clinic.timezone);

  perform public._ensure_queue_session(p_clinic_id, v_today);

  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = v_today
  for update;

  if v_session.is_paused then
    raise exception 'Queue is currently paused. Resume the queue before calling the next patient.'
      using errcode = '22023';
  end if;

  -- Check if someone is currently consulting
  select * into v_current
  from public.appointments
  where queue_session_id = v_session.id
    and status = 'consulting'
  for update;

  if found then
    if not p_complete_current then
      raise exception 'Complete or skip the currently consulting patient (#%) first.', v_current.queue_number
        using errcode = '22023';
    end if;

    update public.appointments
    set status = 'completed', completed_at = now(), updated_at = now()
    where id = v_current.id;

    v_completed_id := v_current.id;

    insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
    values (
      p_clinic_id, v_session.id, v_current.id, auth.uid(), 'completed',
      jsonb_build_object('queue_number', v_current.queue_number, 'auto_completed_on_next', true)
    );
  end if;

  -- Clear pointer before promoting next patient
  update public.queue_sessions
  set current_appointment_id = null
  where id = v_session.id;

  -- Pick next eligible waiting patient (FIFO)
  select * into v_next
  from public.appointments
  where queue_session_id = v_session.id
    and status = 'waiting'
  order by queue_number asc
  limit 1
  for update;

  if found then
    update public.appointments
    set status = 'consulting', called_at = now(), updated_at = now()
    where id = v_next.id
    returning * into v_next;

    update public.queue_sessions
    set current_queue_number = v_next.queue_number,
        current_appointment_id = v_next.id
    where id = v_session.id;

    insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
    values (
      p_clinic_id, v_session.id, v_next.id, auth.uid(), 'called',
      jsonb_build_object('queue_number', v_next.queue_number)
    );
  end if;

  v_session := public._recompute_session_aggregates(v_session.id);

  return jsonb_build_object(
    'completed_appointment_id', v_completed_id,
    'called_appointment_id', v_next.id,
    'current_queue_number', v_session.current_queue_number,
    'waiting_count', v_session.waiting_count,
    'completed_count', v_session.completed_count,
    'has_next', (v_next.id is not null),
    'version', v_session.version
  );
end;
$$;

create or replace function public.doctor_complete_current_patient(
  p_clinic_id uuid,
  p_appointment_id uuid default null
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
  v_appt public.appointments;
begin
  v_clinic := public._assert_clinic_owner(p_clinic_id);
  v_today := public._compute_clinic_today(v_clinic.timezone);

  perform public._ensure_queue_session(p_clinic_id, v_today);

  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = v_today
  for update;

  if p_appointment_id is not null then
    select * into v_appt
    from public.appointments
    where id = p_appointment_id and clinic_id = p_clinic_id
    for update;
  else
    select * into v_appt
    from public.appointments
    where queue_session_id = v_session.id and status = 'consulting'
    limit 1
    for update;
  end if;

  if not found then
    raise exception 'No consulting patient found to complete.' using errcode = 'P0002';
  end if;

  if v_appt.status <> 'consulting' then
    raise exception 'Only a currently consulting patient can be marked completed.' using errcode = '22023';
  end if;

  update public.appointments
  set status = 'completed', completed_at = now(), updated_at = now()
  where id = v_appt.id;

  insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
  values (
    p_clinic_id, v_appt.queue_session_id, v_appt.id, auth.uid(), 'completed',
    jsonb_build_object('queue_number', v_appt.queue_number)
  );

  v_session := public._recompute_session_aggregates(v_appt.queue_session_id);

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'queue_number', v_appt.queue_number,
    'completed_count', v_session.completed_count,
    'waiting_count', v_session.waiting_count,
    'version', v_session.version
  );
end;
$$;

create or replace function public.doctor_skip_patient(
  p_clinic_id uuid,
  p_appointment_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_appt public.appointments;
  v_session public.queue_sessions;
begin
  perform public._assert_clinic_owner(p_clinic_id);

  select * into v_appt
  from public.appointments
  where id = p_appointment_id and clinic_id = p_clinic_id
  for update;

  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  select * into v_session
  from public.queue_sessions
  where id = v_appt.queue_session_id
  for update;

  if v_appt.status not in ('waiting', 'consulting') then
    raise exception 'Only waiting or consulting patients can be skipped.' using errcode = '22023';
  end if;

  update public.appointments
  set status = 'skipped', skipped_at = now(), updated_at = now()
  where id = v_appt.id;

  insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
  values (
    p_clinic_id, v_session.id, v_appt.id, auth.uid(), 'skipped',
    jsonb_build_object('queue_number', v_appt.queue_number)
  );

  v_session := public._recompute_session_aggregates(v_session.id);

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'queue_number', v_appt.queue_number,
    'status', 'skipped',
    'version', v_session.version
  );
end;
$$;

create or replace function public.doctor_recall_patient(
  p_clinic_id uuid,
  p_appointment_id uuid,
  p_move_to_consulting boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_appt public.appointments;
  v_session public.queue_sessions;
  v_new_status text := 'waiting';
  v_has_consulting boolean;
begin
  perform public._assert_clinic_owner(p_clinic_id);

  select * into v_appt
  from public.appointments
  where id = p_appointment_id and clinic_id = p_clinic_id
  for update;

  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  if v_appt.status <> 'skipped' then
    raise exception 'Only skipped patients can be recalled.' using errcode = '22023';
  end if;

  select * into v_session
  from public.queue_sessions
  where id = v_appt.queue_session_id
  for update;

  if p_move_to_consulting then
    if v_session.is_paused then
      raise exception 'Resume the queue before calling a recalled patient directly.' using errcode = '22023';
    end if;

    select exists (
      select 1 from public.appointments
      where queue_session_id = v_session.id and status = 'consulting'
    ) into v_has_consulting;

    if v_has_consulting then
      raise exception 'Another patient is currently consulting. Complete or skip them first.' using errcode = '22023';
    end if;

    v_new_status := 'consulting';
  end if;

  update public.appointments
  set
    status = v_new_status,
    called_at = case when v_new_status = 'consulting' then now() else called_at end,
    updated_at = now()
  where id = v_appt.id;

  if v_new_status = 'consulting' then
    update public.queue_sessions
    set current_queue_number = v_appt.queue_number,
        current_appointment_id = v_appt.id
    where id = v_session.id;
  end if;

  insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
  values (
    p_clinic_id, v_session.id, v_appt.id, auth.uid(), 'recalled',
    jsonb_build_object('queue_number', v_appt.queue_number, 'new_status', v_new_status)
  );

  v_session := public._recompute_session_aggregates(v_session.id);

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'queue_number', v_appt.queue_number,
    'status', v_new_status,
    'version', v_session.version
  );
end;
$$;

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

  if not v_is_owner and v_appt.patient_id <> v_uid then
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
    v_appt.clinic_id, v_session.id, v_appt.id, v_uid, 'cancelled',
    jsonb_build_object('queue_number', v_appt.queue_number, 'cancelled_by', case when v_is_owner then 'doctor' else 'patient' end)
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
-- Doctor Read RPCs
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

  select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at asc), '[]'::jsonb)
  into v_result
  from public.clinics c
  join public.doctors d on d.id = c.doctor_id
  where d.user_id = v_uid;

  return v_result;
end;
$$;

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
    'patient_name', p.full_name,
    'mobile_number', p.mobile_number,
    'booking_timestamp', a.booking_timestamp,
    'called_at', a.called_at,
    'status', a.status,
    'notes', a.notes
  ) into v_current
  from public.appointments a
  join public.profiles p on p.id = a.patient_id
  where a.queue_session_id = v_session.id
    and a.status = 'consulting'
  limit 1;

  select jsonb_build_object(
    'id', a.id,
    'queue_number', a.queue_number,
    'patient_name', p.full_name,
    'mobile_number', p.mobile_number,
    'booking_timestamp', a.booking_timestamp,
    'status', a.status,
    'notes', a.notes
  ) into v_next
  from public.appointments a
  join public.profiles p on p.id = a.patient_id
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
        'patient_name', p.full_name,
        'mobile_number', p.mobile_number,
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
  join public.profiles p on p.id = a.patient_id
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
        'patient_name', p.full_name,
        'mobile_number', p.mobile_number,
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
  join public.profiles p on p.id = a.patient_id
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
-- Patient Discovery, Sanctuary, Booking & History RPCs
-- ---------------------------------------------------------------------------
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

create or replace function public.join_clinic(p_clinic_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_code text := upper(trim(coalesce(p_clinic_code, '')));
  v_clinic public.clinics;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  if not exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'Please complete your patient profile first.' using errcode = 'P0002';
  end if;

  select * into v_clinic
  from public.clinics
  where upper(clinic_code) = v_code;

  if not found then
    raise exception 'No clinic found with ID "%". Please check and try again.', v_code
      using errcode = 'P0002';
  end if;

  insert into public.clinic_memberships (clinic_id, patient_id, joined_at, last_visited_at)
  values (v_clinic.id, v_uid, now(), now())
  on conflict (clinic_id, patient_id) do update set
    last_visited_at = now();

  return public.get_clinic_sanctuary_state(v_clinic.id, null);
end;
$$;

create or replace function public.get_joined_clinics()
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
      jsonb_build_object(
        'id', c.id,
        'clinic_name', c.clinic_name,
        'clinic_code', c.clinic_code,
        'doctor_display_name', c.doctor_display_name,
        'specialization', c.specialization,
        'city', c.city,
        'is_open', c.is_open,
        'is_queue_paused', coalesce(s.is_paused, c.is_queue_paused),
        'current_queue_number', coalesce(s.current_queue_number, 0),
        'waiting_count', coalesce(s.waiting_count, 0),
        'last_visited_at', m.last_visited_at
      )
      order by m.last_visited_at desc
    ),
    '[]'::jsonb
  )
  into v_result
  from public.clinic_memberships m
  join public.clinics c on c.id = m.clinic_id
  left join public.queue_sessions s
    on s.clinic_id = c.id
   and s.session_date = public._compute_clinic_today(c.timezone)
  where m.patient_id = v_uid;

  return v_result;
end;
$$;

create or replace function public.get_clinic_sanctuary_state(
  p_clinic_id uuid,
  p_date date default null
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
  v_my_appt public.appointments;
  v_has_other_consulting boolean := false;
  v_patients_ahead int := 0;
  v_est_wait int := 0;
  v_my_appt_json jsonb := null;
  v_profile_image text;
  v_qualification text;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  if not public.is_clinic_member(p_clinic_id, v_uid)
     and not public.is_clinic_owner(p_clinic_id, v_uid) then
    raise exception 'Join this clinic first to view its live sanctuary.' using errcode = '42501';
  end if;

  select c.*, d.profile_image, d.qualification
  into v_clinic.id, v_clinic.doctor_id, v_clinic.clinic_name, v_clinic.clinic_code,
       v_clinic.doctor_display_name, v_clinic.specialization, v_clinic.clinic_address,
       v_clinic.city, v_clinic.state, v_clinic.pincode, v_clinic.contact_number,
       v_clinic.consultation_start_time, v_clinic.consultation_end_time,
       v_clinic.working_days, v_clinic.average_consultation_duration,
       v_clinic.daily_patient_capacity, v_clinic.is_open, v_clinic.is_queue_paused,
       v_clinic.is_accepting_bookings, v_clinic.timezone, v_clinic.share_url,
       v_clinic.created_at, v_clinic.updated_at, v_profile_image, v_qualification
  from public.clinics c
  join public.doctors d on d.id = c.doctor_id
  where c.id = p_clinic_id;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
  end if;

  v_today := coalesce(p_date, public._compute_clinic_today(v_clinic.timezone));
  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  select count(*) into v_active_count
  from public.appointments
  where queue_session_id = v_session.id
    and status <> 'cancelled';

  -- Check if someone is currently consulting (boolean only — NO PII)
  select (v_session.current_appointment_id is not null) into v_has_other_consulting;

  -- Fetch ONLY the calling patient's active appointment for today
  select * into v_my_appt
  from public.appointments
  where queue_session_id = v_session.id
    and patient_id = v_uid
    and status in ('waiting', 'consulting', 'skipped')
  limit 1;

  if found then
    if v_my_appt.status = 'consulting' then
      v_patients_ahead := 0;
    elsif v_my_appt.status = 'waiting' then
      select count(*) into v_patients_ahead
      from public.appointments
      where queue_session_id = v_session.id
        and status = 'waiting'
        and queue_number < v_my_appt.queue_number;

      if v_has_other_consulting and v_session.current_appointment_id <> v_my_appt.id then
        v_patients_ahead := v_patients_ahead + 1;
      end if;
    else
      v_patients_ahead := 0;
    end if;

    v_est_wait := v_patients_ahead * v_clinic.average_consultation_duration;

    v_my_appt_json := jsonb_build_object(
      'id', v_my_appt.id,
      'queue_number', v_my_appt.queue_number,
      'appointment_date', v_my_appt.appointment_date,
      'booking_timestamp', v_my_appt.booking_timestamp,
      'status', v_my_appt.status,
      'notes', v_my_appt.notes,
      'patients_ahead', v_patients_ahead,
      'estimated_wait_minutes', v_est_wait
    );
  else
    v_patients_ahead := v_session.waiting_count + (case when v_has_other_consulting then 1 else 0 end);
    v_est_wait := v_patients_ahead * v_clinic.average_consultation_duration;
  end if;

  return jsonb_build_object(
    'clinic', jsonb_build_object(
      'id', v_clinic.id,
      'clinic_name', v_clinic.clinic_name,
      'clinic_code', v_clinic.clinic_code,
      'doctor_display_name', v_clinic.doctor_display_name,
      'specialization', v_clinic.specialization,
      'qualification', v_qualification,
      'doctor_profile_image', v_profile_image,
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
      'is_queue_paused', v_session.is_paused,
      'is_accepting_bookings', v_session.is_accepting_bookings,
      'share_url', v_clinic.share_url
    ),
    'queue', jsonb_build_object(
      'session_id', v_session.id,
      'session_date', v_today,
      'current_queue_number', v_session.current_queue_number,
      'is_someone_consulting', v_has_other_consulting,
      'waiting_count', v_session.waiting_count,
      'completed_count', v_session.completed_count,
      'active_count', coalesce(v_active_count, 0),
      'capacity_reached', (coalesce(v_active_count, 0) >= v_clinic.daily_patient_capacity),
      'is_open', v_session.is_clinic_open,
      'is_paused', v_session.is_paused,
      'is_accepting_bookings', v_session.is_accepting_bookings,
      'patients_ahead_if_booking_now', (v_session.waiting_count + (case when v_has_other_consulting then 1 else 0 end)),
      'estimated_wait_minutes', v_est_wait,
      'version', v_session.version,
      'updated_at', v_session.updated_at
    ),
    'my_appointment', v_my_appt_json
  );
end;
$$;

create or replace function public.book_appointment(
  p_clinic_id uuid,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_profile public.profiles;
  v_clinic public.clinics;
  v_today date;
  v_session public.queue_sessions;
  v_active_count int;
  v_next_qnum int;
  v_appt public.appointments;
  v_patients_ahead int;
  v_est_wait int;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then
    raise exception 'Please complete your patient profile before booking.' using errcode = 'P0002';
  end if;

  -- Lock clinic row to read consistent open/capacity settings
  select * into v_clinic
  from public.clinics
  where id = p_clinic_id
  for share;

  if not found then
    raise exception 'Clinic not found.' using errcode = 'P0002';
  end if;

  if not v_clinic.is_open then
    raise exception 'This clinic is currently closed and not accepting bookings.'
      using errcode = '22023';
  end if;

  v_today := public._compute_clinic_today(v_clinic.timezone);
  perform public._ensure_queue_session(p_clinic_id, v_today);

  -- CRITICAL: Serialize concurrent bookings for this clinic/day with FOR UPDATE
  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = v_today
  for update;

  if not v_session.is_accepting_bookings or not v_clinic.is_accepting_bookings then
    raise exception 'New bookings are temporarily paused by the doctor.'
      using errcode = '22023';
  end if;

  -- Check duplicate active booking
  if exists (
    select 1 from public.appointments
    where clinic_id = p_clinic_id
      and patient_id = v_uid
      and appointment_date = v_today
      and status in ('waiting', 'consulting', 'skipped')
  ) then
    raise exception 'You already have an active appointment at this clinic today.'
      using errcode = '23505';
  end if;

  -- Check daily capacity (cancelled bookings do not consume capacity)
  select count(*) into v_active_count
  from public.appointments
  where queue_session_id = v_session.id
    and status <> 'cancelled';

  if v_active_count >= v_clinic.daily_patient_capacity then
    raise exception 'Today''s booking capacity (% patients) has been reached.', v_clinic.daily_patient_capacity
      using errcode = '22023';
  end if;

  -- Ensure patient is recorded as a member of this sanctuary
  insert into public.clinic_memberships (clinic_id, patient_id, joined_at, last_visited_at)
  values (p_clinic_id, v_uid, now(), now())
  on conflict (clinic_id, patient_id) do update set
    last_visited_at = now();

  -- Assign next strictly sequential FIFO queue number
  v_next_qnum := v_session.last_issued_queue_number + 1;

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
    notes
  )
  values (
    p_clinic_id,
    v_uid,
    v_session.id,
    v_next_qnum,
    v_today,
    now(),
    'waiting',
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_appt;

  insert into public.queue_events (clinic_id, queue_session_id, appointment_id, actor_id, event_type, metadata)
  values (
    p_clinic_id, v_session.id, v_appt.id, v_uid, 'booked',
    jsonb_build_object('queue_number', v_next_qnum)
  );

  v_session := public._recompute_session_aggregates(v_session.id);

  -- Calculate patients ahead accurately right after booking
  select count(*) into v_patients_ahead
  from public.appointments
  where queue_session_id = v_session.id
    and status = 'waiting'
    and queue_number < v_appt.queue_number;

  if v_session.current_appointment_id is not null then
    v_patients_ahead := v_patients_ahead + 1;
  end if;

  v_est_wait := v_patients_ahead * v_clinic.average_consultation_duration;

  return jsonb_build_object(
    'appointment_id', v_appt.id,
    'clinic_id', v_clinic.id,
    'clinic_name', v_clinic.clinic_name,
    'clinic_code', v_clinic.clinic_code,
    'doctor_name', v_clinic.doctor_display_name,
    'patient_name', v_profile.full_name,
    'queue_number', v_appt.queue_number,
    'appointment_date', v_appt.appointment_date,
    'current_queue_number', v_session.current_queue_number,
    'patients_ahead', v_patients_ahead,
    'estimated_wait_minutes', v_est_wait,
    'status', v_appt.status,
    'version', v_session.version
  );
end;
$$;

create or replace function public.get_patient_appointments(
  p_filter text default 'all'
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rows jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'clinic_id', c.id,
        'clinic_name', c.clinic_name,
        'clinic_code', c.clinic_code,
        'doctor_display_name', c.doctor_display_name,
        'specialization', c.specialization,
        'city', c.city,
        'queue_number', a.queue_number,
        'appointment_date', a.appointment_date,
        'booking_timestamp', a.booking_timestamp,
        'status', a.status,
        'notes', a.notes,
        'current_queue_number', coalesce(s.current_queue_number, 0),
        'is_clinic_open', c.is_open,
        'is_queue_paused', coalesce(s.is_paused, false),
        'average_consultation_duration', c.average_consultation_duration,
        'patients_ahead', case
          when a.status = 'waiting' then (
            select count(*) from public.appointments a2
            where a2.queue_session_id = a.queue_session_id
              and a2.status = 'waiting'
              and a2.queue_number < a.queue_number
          ) + (case when s.current_appointment_id is not null then 1 else 0 end)
          else 0
        end
      )
      order by a.appointment_date desc, a.booking_timestamp desc
    ),
    '[]'::jsonb
  )
  into v_rows
  from public.appointments a
  join public.clinics c on c.id = a.clinic_id
  left join public.queue_sessions s on s.id = a.queue_session_id
  where a.patient_id = v_uid
    and (
      case lower(coalesce(p_filter, 'all'))
        when 'active' then a.status in ('waiting', 'consulting', 'skipped')
        when 'completed' then a.status = 'completed'
        when 'cancelled' then a.status = 'cancelled'
        else true
      end
    );

  return v_rows;
end;
$$;

-- ---------------------------------------------------------------------------
-- Grant EXECUTE on public RPCs to authenticated users only
-- ---------------------------------------------------------------------------
grant execute on function public.upsert_doctor_profile(text, text, text, text, text, text, text) to authenticated;
grant execute on function public.upsert_patient_profile(text, text, text, date) to authenticated;
grant execute on function public.create_clinic(text, text, text, text, text, text, text, text, time, time, text[], integer, integer, text) to authenticated;
grant execute on function public.update_clinic_settings(uuid, text, text, text, text, text, text, text, text, time, time, text[], integer, integer) to authenticated;
grant execute on function public.set_clinic_open_status(uuid, boolean) to authenticated;
grant execute on function public.set_queue_paused(uuid, boolean) to authenticated;
grant execute on function public.set_bookings_accepting(uuid, boolean) to authenticated;
grant execute on function public.doctor_call_next_patient(uuid, boolean) to authenticated;
grant execute on function public.doctor_complete_current_patient(uuid, uuid) to authenticated;
grant execute on function public.doctor_skip_patient(uuid, uuid) to authenticated;
grant execute on function public.doctor_recall_patient(uuid, uuid, boolean) to authenticated;
grant execute on function public.cancel_appointment(uuid, text) to authenticated;
grant execute on function public.get_doctor_clinics() to authenticated;
grant execute on function public.get_doctor_dashboard(uuid, date) to authenticated;
grant execute on function public.get_doctor_queue_list(uuid, date) to authenticated;
grant execute on function public.get_doctor_appointments(uuid, text) to authenticated;
grant execute on function public.lookup_clinic_by_code(text) to authenticated;
grant execute on function public.join_clinic(text) to authenticated;
grant execute on function public.get_joined_clinics() to authenticated;
grant execute on function public.get_clinic_sanctuary_state(uuid, date) to authenticated;
grant execute on function public.book_appointment(uuid, text) to authenticated;
grant execute on function public.get_patient_appointments(text) to authenticated;
