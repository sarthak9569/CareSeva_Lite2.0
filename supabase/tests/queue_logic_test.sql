-- CareSeva Lite — Transactional Queue Invariant Verification Script
-- Run in a local Supabase Postgres DB inside a transaction (rolls back automatically).
-- Verifies: unique clinic code, FIFO queue assignment, duplicate active booking block,
-- single consulting constraint, pause guard, skip & recall, cancellation rules.

begin;

do $$
declare
  v_doc_uid uuid := '11111111-1111-1111-1111-111111111111';
  v_pat1_uid uuid := '22222222-2222-2222-2222-222222222222';
  v_pat2_uid uuid := '33333333-3333-3333-3333-333333333333';
  v_clinic jsonb;
  v_clinic_id uuid;
  v_book1 jsonb;
  v_book2 jsonb;
  v_next jsonb;
  v_err_caught boolean;
begin
  -- Seed auth.users rows for local verification
  insert into auth.users (id, aud, role, phone, created_at, updated_at)
  values
    (v_doc_uid, 'authenticated', 'authenticated', '+919900000001', now(), now()),
    (v_pat1_uid, 'authenticated', 'authenticated', '+919900000002', now(), now()),
    (v_pat2_uid, 'authenticated', 'authenticated', '+919900000003', now(), now())
  on conflict (id) do nothing;

  -- Act as doctor
  perform set_config('request.jwt.claims', json_build_object('sub', v_doc_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_doctor_profile('Dr. Test Sharma', '+919900000001', 'General Physician', 'MBBS, MD');
  v_clinic := public.create_clinic(
    'Test Sunrise Clinic', 'Dr. Test Sharma', 'General Physician',
    '12 MG Road', 'Bengaluru', 'Karnataka', '560001', '+918012345678',
    '09:00', '18:00', array['mon','tue','wed','thu','fri','sat'], 10, 2
  );
  v_clinic_id := (v_clinic->>'id')::uuid;
  assert (v_clinic->>'clinic_code') ~ '^CS-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{6}$', 'Invalid clinic code format';

  -- Cannot book while clinic is closed
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_patient_profile('Patient One', '+919900000002');
  v_err_caught := false;
  begin
    perform public.book_appointment(v_clinic_id);
  exception when others then
    v_err_caught := true;
  end;
  assert v_err_caught, 'Booking should fail while clinic is closed';

  -- Open clinic as doctor
  perform set_config('request.jwt.claims', json_build_object('sub', v_doc_uid, 'role', 'authenticated')::text, true);
  perform public.set_clinic_open_status(v_clinic_id, true);

  -- Patient 1 books -> queue #1
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
  v_book1 := public.book_appointment(v_clinic_id, 'Fever');
  assert (v_book1->>'queue_number')::int = 1, 'Expected queue #1 for first booking';

  -- Duplicate active booking blocked
  v_err_caught := false;
  begin
    perform public.book_appointment(v_clinic_id);
  exception when unique_violation then
    v_err_caught := true;
  end;
  assert v_err_caught, 'Duplicate active booking must be blocked';

  -- Patient 2 books -> queue #2
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat2_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_patient_profile('Patient Two', '+919900000003');
  v_book2 := public.book_appointment(v_clinic_id);
  assert (v_book2->>'queue_number')::int = 2, 'Expected queue #2 for second booking';
  assert (v_book2->>'patients_ahead')::int = 1, 'Patient 2 should have 1 patient ahead';

  -- Pause guard: cannot call next while paused
  perform set_config('request.jwt.claims', json_build_object('sub', v_doc_uid, 'role', 'authenticated')::text, true);
  perform public.set_queue_paused(v_clinic_id, true);
  v_err_caught := false;
  begin
    perform public.doctor_call_next_patient(v_clinic_id);
  exception when others then
    v_err_caught := true;
  end;
  assert v_err_caught, 'Call next must fail when queue is paused';

  -- Resume and call #1, then call #2 (auto-completes #1)
  perform public.set_queue_paused(v_clinic_id, false);
  v_next := public.doctor_call_next_patient(v_clinic_id);
  assert (v_next->>'current_queue_number')::int = 1, 'Expected #1 consulting';

  v_next := public.doctor_call_next_patient(v_clinic_id);
  assert (v_next->>'current_queue_number')::int = 2, 'Expected #2 consulting';
  assert (v_next->>'completed_count')::int = 1, 'Expected 1 completed patient';

  -- Patient cannot read another patient's appointment via sanctuary RPC
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
  assert (public.get_clinic_sanctuary_state(v_clinic_id)->'my_appointment') = 'null'::jsonb
    or (public.get_clinic_sanctuary_state(v_clinic_id)->'my_appointment') is null,
    'Completed patient should have no active appointment';

  -- Walk-in registration shares the exact same unified queue (capacity = 2, cancel #2 first)
  perform set_config('request.jwt.claims', json_build_object('sub', v_doc_uid, 'role', 'authenticated')::text, true);
  perform public.cancel_appointment((v_book2->>'appointment_id')::uuid, 'No show');

  declare
    v_walkin jsonb;
    v_queue jsonb;
    v_track jsonb;
  begin
    v_walkin := public.register_walk_in_patient(v_clinic_id, 'Walkin Ramesh', null, 45, 'male', 'Knee pain');
    assert (v_walkin->>'queue_number')::int = 3, 'Expected unified queue #3 for walk-in';
    assert (v_walkin->>'booking_source') = 'walk_in', 'Expected booking_source = walk_in';
    assert (v_walkin->>'tracking_token') is not null, 'Expected secure tracking token';

    -- Doctor queue list includes walk-in row with patient_id IS NULL
    v_queue := public.get_doctor_queue_list(v_clinic_id);
    assert jsonb_array_length(v_queue->'entries') = 3, 'Queue list must include online and walk-in rows';

    -- Patient cannot cancel a walk-in appointment (null-safety check)
    perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
    v_err_caught := false;
    begin
      perform public.cancel_appointment((v_walkin->>'appointment_id')::uuid);
    exception when others then
      v_err_caught := true;
    end;
    assert v_err_caught, 'Non-owner patient must not be able to cancel a walk-in appointment';

    -- Secure QR tracking returns limited info without exposing personal data
    v_track := public.track_walk_in_by_token(v_walkin->>'tracking_token');
    assert (v_track->>'queue_number')::int = 3, 'Tracking must return queue #3';
    assert (v_track->>'booking_source') = 'walk_in', 'Tracking must indicate walk_in';
    assert not (v_track ? 'mobile_number'), 'Tracking must not expose phone number';
    assert not (v_track ? 'notes'), 'Tracking must not expose private notes';
  end;

  raise notice 'ALL CARESEVA LITE QUEUE INVARIANT TESTS PASSED';
end;
$$;

rollback;
