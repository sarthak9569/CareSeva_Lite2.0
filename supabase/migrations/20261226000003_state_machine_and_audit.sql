-- CareSeva Lite — Migration 008: Strict Queue State Machine & Immutable Audit Trail

-- ---------------------------------------------------------------------------
-- 1. Extend queue_events and enforce append-only immutability
-- ---------------------------------------------------------------------------
alter table public.queue_events
  add column if not exists actor_role text,
  add column if not exists previous_status text,
  add column if not exists new_status text;

create or replace function public._prevent_queue_events_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'queue_events audit records are immutable.' using errcode = '42501';
end;
$$;

drop trigger if exists trg_queue_events_immutable on public.queue_events;
create trigger trg_queue_events_immutable
  before update or delete on public.queue_events
  for each row execute function public._prevent_queue_events_mutation();

-- ---------------------------------------------------------------------------
-- 2. Enforce valid appointment status transitions at the database level
-- ---------------------------------------------------------------------------
create or replace function public._enforce_appointment_status_transition()
returns trigger
language plpgsql
as $$
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  if old.status = 'waiting' and new.status in ('consulting', 'skipped', 'cancelled') then
    return new;
  elsif old.status = 'consulting' and new.status in ('completed', 'skipped', 'cancelled') then
    return new;
  elsif old.status = 'skipped' and new.status in ('waiting', 'consulting', 'cancelled') then
    return new;
  else
    raise exception 'Invalid queue transition from "%" to "%".', old.status, new.status
      using errcode = '22023';
  end if;
end;
$$;

drop trigger if exists trg_appointments_valid_transition on public.appointments;
create trigger trg_appointments_valid_transition
  before update of status on public.appointments
  for each row execute function public._enforce_appointment_status_transition();

-- ---------------------------------------------------------------------------
-- 3. Strengthen queue RPCs with RBAC role checks, optimistic version guard & audit fields
-- ---------------------------------------------------------------------------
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
  v_ctx record;
  v_today date;
  v_session public.queue_sessions;
  v_clinic public.clinics;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);
  v_clinic := v_ctx.clinic;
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

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, actor_role, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    v_ctx.actor_role,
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
  v_ctx record;
  v_today date;
  v_session public.queue_sessions;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);
  v_today := public._compute_clinic_today((v_ctx.clinic).timezone);

  update public.clinics
  set is_queue_paused = p_is_paused, updated_at = now()
  where id = p_clinic_id;

  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  update public.queue_sessions
  set
    is_paused = p_is_paused,
    version = version + 1,
    updated_at = now()
  where id = v_session.id
  returning * into v_session;

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, actor_role, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    v_ctx.actor_role,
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
  v_ctx record;
  v_today date;
  v_session public.queue_sessions;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);
  v_today := public._compute_clinic_today((v_ctx.clinic).timezone);

  update public.clinics
  set is_accepting_bookings = p_accepting, updated_at = now()
  where id = p_clinic_id;

  v_session := public._ensure_queue_session(p_clinic_id, v_today);

  update public.queue_sessions
  set
    is_accepting_bookings = p_accepting,
    version = version + 1,
    updated_at = now()
  where id = v_session.id
  returning * into v_session;

  insert into public.queue_events (clinic_id, queue_session_id, actor_id, actor_role, event_type)
  values (
    p_clinic_id,
    v_session.id,
    auth.uid(),
    v_ctx.actor_role,
    case when p_accepting then 'bookings_resumed' else 'bookings_paused' end
  );

  return jsonb_build_object(
    'is_accepting_bookings', v_session.is_accepting_bookings,
    'session_id', v_session.id,
    'version', v_session.version
  );
end;
$$;

drop function if exists public.doctor_call_next_patient(uuid, boolean);
create or replace function public.doctor_call_next_patient(
  p_clinic_id uuid,
  p_complete_current boolean default true,
  p_expected_version bigint default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ctx record;
  v_today date;
  v_session public.queue_sessions;
  v_current public.appointments;
  v_next public.appointments;
  v_completed_id uuid := null;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);
  v_today := public._compute_clinic_today((v_ctx.clinic).timezone);

  perform public._ensure_queue_session(p_clinic_id, v_today);

  select * into v_session
  from public.queue_sessions
  where clinic_id = p_clinic_id and session_date = v_today
  for update;

  if p_expected_version is not null and v_session.version <> p_expected_version then
    raise exception 'Queue was just updated by another action. Please review and try again.'
      using errcode = '40001';
  end if;

  if v_session.is_paused then
    raise exception 'Queue is currently paused. Resume the queue before calling the next patient.'
      using errcode = '22023';
  end if;

  select * into v_current
  from public.appointments
  where queue_session_id = v_session.id and status = 'consulting'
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

    insert into public.queue_events (
      clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
      event_type, previous_status, new_status, metadata
    )
    values (
      p_clinic_id, v_session.id, v_current.id, auth.uid(), v_ctx.actor_role,
      'completed', 'consulting', 'completed',
      jsonb_build_object(
        'queue_number', v_current.queue_number,
        'booking_source', v_current.booking_source,
        'auto_completed_on_next', true
      )
    );
  end if;

  update public.queue_sessions
  set current_appointment_id = null
  where id = v_session.id;

  select * into v_next
  from public.appointments
  where queue_session_id = v_session.id and status = 'waiting'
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

    insert into public.queue_events (
      clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
      event_type, previous_status, new_status, metadata
    )
    values (
      p_clinic_id, v_session.id, v_next.id, auth.uid(), v_ctx.actor_role,
      'called', 'waiting', 'consulting',
      jsonb_build_object(
        'queue_number', v_next.queue_number,
        'booking_source', v_next.booking_source
      )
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
  v_ctx record;
  v_today date;
  v_session public.queue_sessions;
  v_appt public.appointments;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);
  v_today := public._compute_clinic_today((v_ctx.clinic).timezone);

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

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, previous_status, new_status, metadata
  )
  values (
    p_clinic_id, v_appt.queue_session_id, v_appt.id, auth.uid(), v_ctx.actor_role,
    'completed', 'consulting', 'completed',
    jsonb_build_object('queue_number', v_appt.queue_number, 'booking_source', v_appt.booking_source)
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
  v_ctx record;
  v_appt public.appointments;
  v_prev_status text;
  v_session public.queue_sessions;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);

  select * into v_appt
  from public.appointments
  where id = p_appointment_id and clinic_id = p_clinic_id
  for update;

  if not found then
    raise exception 'Appointment not found.' using errcode = 'P0002';
  end if;

  v_prev_status := v_appt.status;

  select * into v_session
  from public.queue_sessions
  where id = v_appt.queue_session_id
  for update;

  update public.appointments
  set status = 'skipped', skipped_at = now(), updated_at = now()
  where id = v_appt.id;

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, previous_status, new_status, metadata
  )
  values (
    p_clinic_id, v_session.id, v_appt.id, auth.uid(), v_ctx.actor_role,
    'skipped', v_prev_status, 'skipped',
    jsonb_build_object('queue_number', v_appt.queue_number, 'booking_source', v_appt.booking_source)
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
  v_ctx record;
  v_appt public.appointments;
  v_session public.queue_sessions;
  v_new_status text := 'waiting';
  v_has_consulting boolean;
begin
  select * into v_ctx from public._assert_clinic_role(p_clinic_id, array['owner', 'doctor']);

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

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, previous_status, new_status, metadata
  )
  values (
    p_clinic_id, v_session.id, v_appt.id, auth.uid(), v_ctx.actor_role,
    'recalled', 'skipped', v_new_status,
    jsonb_build_object('queue_number', v_appt.queue_number, 'booking_source', v_appt.booking_source)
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
  v_prev_status text;
  v_session public.queue_sessions;
  v_staff_role text;
  v_actor_role text;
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

  v_staff_role := public.get_clinic_role(v_appt.clinic_id, v_uid);

  if v_staff_role in ('owner', 'doctor') then
    v_actor_role := v_staff_role;
  elsif v_staff_role = 'receptionist' then
    if v_appt.status = 'consulting' then
      raise exception 'Only the doctor can cancel a currently consulting patient.' using errcode = '42501';
    end if;
    v_actor_role := 'receptionist';
  elsif v_appt.patient_id is not distinct from v_uid then
    if v_appt.status = 'consulting' then
      raise exception 'Your consultation has already started. Please inform the clinic staff.' using errcode = '22023';
    end if;
    v_actor_role := 'patient';
  else
    raise exception 'You are not authorized to cancel this appointment.' using errcode = '42501';
  end if;

  if v_appt.status = 'completed' then
    raise exception 'Completed appointments cannot be cancelled.' using errcode = '22023';
  end if;

  if v_appt.status = 'cancelled' then
    return jsonb_build_object('appointment_id', v_appt.id, 'status', 'cancelled', 'already_cancelled', true);
  end if;

  v_prev_status := v_appt.status;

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

  insert into public.queue_events (
    clinic_id, queue_session_id, appointment_id, actor_id, actor_role,
    event_type, previous_status, new_status, metadata
  )
  values (
    v_appt.clinic_id, v_session.id, v_appt.id, v_uid, v_actor_role,
    'cancelled', v_prev_status, 'cancelled',
    jsonb_build_object(
      'queue_number', v_appt.queue_number,
      'booking_source', v_appt.booking_source,
      'cancelled_by', v_actor_role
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
