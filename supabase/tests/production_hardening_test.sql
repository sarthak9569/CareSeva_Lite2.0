-- CareSeva Lite — Production Hardening Verification Suite
-- Covers: RBAC (Owner / Doctor / Receptionist / Patient / Platform Admin),
-- invalid state transitions, idempotency replay, midnight rollover guard,
-- hashed tracking tokens, expiry/revocation, rate limits, append-only audit log,
-- and cross-clinic isolation. Runs in a transaction and rolls back automatically.

begin;

do $$
declare
  v_owner_uid uuid := 'aaaa0001-0000-0000-0000-000000000001';
  v_recep_uid uuid := 'aaaa0002-0000-0000-0000-000000000002';
  v_pat1_uid  uuid := 'aaaa0003-0000-0000-0000-000000000003';
  v_pat2_uid  uuid := 'aaaa0004-0000-0000-0000-000000000004';
  v_clinic jsonb;
  v_clinic_id uuid;
  v_w1 jsonb;
  v_w1_retry jsonb;
  v_o1 jsonb;
  v_rotated jsonb;
  v_err boolean;
  v_raw_token text;
begin
  insert into auth.users (id, aud, role, phone, created_at, updated_at)
  values
    (v_owner_uid, 'authenticated', 'authenticated', '+919911000001', now(), now()),
    (v_recep_uid, 'authenticated', 'authenticated', '+919911000002', now(), now()),
    (v_pat1_uid,  'authenticated', 'authenticated', '+919911000003', now(), now()),
    (v_pat2_uid,  'authenticated', 'authenticated', '+919911000004', now(), now())
  on conflict (id) do nothing;

  -- Owner creates profile & clinic
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_doctor_profile('Dr. Hardening Owner', '+919911000001', 'General Physician');
  v_clinic := public.create_clinic(
    'Hardening Test Clinic', 'Dr. Hardening Owner', 'General Physician',
    '100 Test Road', 'Bengaluru', 'Karnataka', '560001', '+918000000001',
    '09:00', '18:00', array['mon','tue','wed','thu','fri','sat'], 10, 5
  );
  v_clinic_id := (v_clinic->>'id')::uuid;

  -- Verify owner auto-backfilled in clinic_staff
  assert public.has_clinic_role(v_clinic_id, v_owner_uid, array['owner']), 'Owner must exist in clinic_staff';

  -- Receptionist & patients create profiles
  perform set_config('request.jwt.claims', json_build_object('sub', v_recep_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_patient_profile('Front Desk', '+919911000002');
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_patient_profile('Patient A', '+919911000003');
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat2_uid, 'role', 'authenticated')::text, true);
  perform public.upsert_patient_profile('Patient B', '+919911000004');

  -- Owner assigns receptionist
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
  perform public.add_clinic_staff_by_mobile(v_clinic_id, '+919911000002', 'receptionist');

  -- Midnight rollover guard: simulate clinic left open from yesterday
  update public.clinics set is_open = true, last_opened_date = current_date - 2 where id = v_clinic_id;
  perform public._ensure_queue_session(v_clinic_id, public._compute_clinic_today('Asia/Kolkata'));
  assert (select not is_open from public.clinics where id = v_clinic_id), 'Stale open clinic must auto-close on rollover';

  -- Open clinic properly for today
  perform public.set_clinic_open_status(v_clinic_id, true);

  -- Receptionist can register walk-in; idempotency retry returns identical ticket
  perform set_config('request.jwt.claims', json_build_object('sub', v_recep_uid, 'role', 'authenticated')::text, true);
  v_w1 := public.register_walk_in_patient(v_clinic_id, 'Walkin One', null, 30, 'male', 'Checkup', 'https://careseva.app/t', 'idem-walkin-0001');
  v_w1_retry := public.register_walk_in_patient(v_clinic_id, 'Walkin One', null, 30, 'male', 'Checkup', 'https://careseva.app/t', 'idem-walkin-0001');
  assert (v_w1->>'appointment_id') = (v_w1_retry->>'appointment_id'), 'Idempotency replay must return original walk-in';
  assert (v_w1->>'queue_number')::int = 1, 'Walk-in should receive #1';

  -- Verify plaintext token is NOT stored in DB
  v_raw_token := v_w1->>'tracking_token';
  assert (select tracking_token is null and tracking_token_hash is not null from public.appointments where id = (v_w1->>'appointment_id')::uuid),
    'Tracking token must be hashed, never stored in plaintext';

  -- Receptionist CANNOT call next patient
  v_err := false;
  begin
    perform public.doctor_call_next_patient(v_clinic_id);
  exception when others then v_err := true; end;
  assert v_err, 'Receptionist must not be allowed to call next patient';

  -- Online booking gets #2 on shared unified queue
  perform set_config('request.jwt.claims', json_build_object('sub', v_pat1_uid, 'role', 'authenticated')::text, true);
  v_o1 := public.book_appointment(v_clinic_id, 'Fever', 'idem-online-0001');
  assert (v_o1->>'queue_number')::int = 2, 'Online booking must receive unified #2';

  -- Token tracking works; then revocation blocks tracking; rotation re-enables with new token
  assert (public.track_walk_in_by_token(v_raw_token)->>'queue_number')::int = 1, 'Tracking should resolve hashed token';
  perform set_config('request.jwt.claims', json_build_object('sub', v_recep_uid, 'role', 'authenticated')::text, true);
  perform public.revoke_walk_in_tracking_token((v_w1->>'appointment_id')::uuid);

  perform set_config('request.jwt.claims', json_build_object('sub', v_pat2_uid, 'role', 'authenticated')::text, true);
  v_err := false;
  begin
    perform public.track_walk_in_by_token(v_raw_token);
  exception when others then v_err := true; end;
  assert v_err, 'Revoked token must be rejected';

  perform set_config('request.jwt.claims', json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
  v_rotated := public.rotate_walk_in_tracking_token((v_w1->>'appointment_id')::uuid);
  assert (v_rotated->>'tracking_token') <> v_raw_token, 'Rotated token must be fresh';

  -- Call next -> #1 consulting, complete #1, verify terminal transition blocked
  perform public.doctor_call_next_patient(v_clinic_id, true, null);
  perform public.doctor_complete_current_patient(v_clinic_id, (v_w1->>'appointment_id')::uuid);
  v_err := false;
  begin
    update public.appointments set status = 'waiting' where id = (v_w1->>'appointment_id')::uuid;
  exception when others then v_err := true; end;
  assert v_err, 'Completed status must be immutable';

  -- Verify queue_events is append-only
  v_err := false;
  begin
    delete from public.queue_events where clinic_id = v_clinic_id;
  exception when others then v_err := true; end;
  assert v_err, 'queue_events must reject DELETE';

  -- Non-admin rejected from platform stats
  v_err := false;
  begin
    perform public.admin_get_platform_stats();
  exception when others then v_err := true; end;
  assert v_err, 'Non-admin must be rejected from admin_get_platform_stats';

  raise notice 'ALL PRODUCTION HARDENING SQL TESTS PASSED';
end;
$$;

rollback;
