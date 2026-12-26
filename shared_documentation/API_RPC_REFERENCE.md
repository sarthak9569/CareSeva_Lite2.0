# CareSeva Lite — RPC & Backend API Reference

All mutations and privacy-scoped reads are implemented as `SECURITY DEFINER` PostgreSQL functions in `supabase/migrations/20261222000003_rpc_functions.sql` with `SET search_path = public`.

## Profile & Onboarding RPCs
| Function | Access | Purpose |
|---|---|---|
| `upsert_doctor_profile(p_full_name, p_mobile_number, p_specialization, p_qualification, p_email, p_registration_number, p_profile_image)` | Authenticated | Creates/updates `profiles` (`role='doctor'`) and `doctors` row atomically. Prevents overwriting an existing `patient` account role. |
| `upsert_patient_profile(p_full_name, p_mobile_number, p_gender, p_date_of_birth)` | Authenticated | Creates/updates `profiles` (`role='patient'`). Prevents overwriting an existing `doctor` account role. |

## Clinic Management RPCs (Doctor)
| Function | Access | Purpose |
|---|---|---|
| `create_clinic(...)` | Doctor | Generates globally unique `CS-XXXXXX` code, computes `share_url`, inserts clinic, initializes today's `queue_session`. |
| `update_clinic_settings(...)` | Owning Doctor | Updates clinic profile, hours, avg duration, daily capacity. |
| `set_clinic_open_status(p_clinic_id, p_is_open)` | Owning Doctor | Opens/closes clinic; closing prevents new bookings without destroying session state. |
| `set_queue_paused(p_clinic_id, p_is_paused)` | Owning Doctor | Pauses/resumes queue progression on clinic + active session. |
| `set_bookings_accepting(p_clinic_id, p_accepting)` | Owning Doctor | Manually pauses/resumes new patient bookings independently of clinic open state. |

## Queue Operations RPCs (Doctor)
| Function | Access | Purpose |
|---|---|---|
| `doctor_call_next_patient(p_clinic_id, p_complete_current default true)` | Owning Doctor | Transactional row-locked transition. Rejects if paused. Resolves current consulting patient, promotes lowest waiting `queue_number` to `consulting`. |
| `doctor_complete_current_patient(p_clinic_id, p_appointment_id default null)` | Owning Doctor | Marks consulting patient `completed`, updates session aggregates & version. |
| `doctor_skip_patient(p_clinic_id, p_appointment_id)` | Owning Doctor | Marks waiting or consulting patient `skipped`. |
| `doctor_recall_patient(p_clinic_id, p_appointment_id, p_move_to_consulting default false)` | Owning Doctor | Returns a `skipped` patient to `waiting` (or `consulting` if queue active & empty chair). |
| `cancel_appointment(p_appointment_id, p_reason default null)` | Owning Doctor or Owning Patient | Doctor cancels any non-completed appointment; patient cancels own `waiting` or `skipped` appointment. |

## Doctor Read RPCs
| Function | Access | Purpose |
|---|---|---|
| `get_doctor_clinics()` | Doctor | Lists clinics owned by the authenticated doctor (multi-clinic ready). |
| `get_doctor_dashboard(p_clinic_id, p_date default null)` | Owning Doctor | KPIs, open/paused/accepting flags, current consulting, next waiting. |
| `get_doctor_queue_list(p_clinic_id, p_date default null)` | Owning Doctor | Full ordered queue entries with patient name and mobile number. |
| `get_doctor_appointments(p_clinic_id, p_filter default 'today')` | Owning Doctor | Filtered appointments (`today`, `upcoming`, `completed`, `cancelled`, `all`). |

## Walk-in Registration & Ticket Tracking RPCs (`20261223000001_walk_in_registration.sql`)
| Function | Access | Purpose |
|---|---|---|
| `register_walk_in_patient(p_clinic_id, p_full_name, p_mobile_number default null, p_age default null, p_gender default null, p_notes default null, p_track_base_url default 'https://careseva.app/t')` | Owning Doctor | Uses identical `clinics FOR SHARE` + `queue_sessions FOR UPDATE` locks as `book_appointment`. Creates unified queue entry with `booking_source='walk_in'`, `patient_id=NULL`, `registered_by=auth.uid()`, and unique `tracking_token`. Returns full ticket payload. |
| `track_walk_in_by_token(p_tracking_token)` | Authenticated | Looks up single walk-in ticket by unguessable token. Returns limited aggregate queue state & ticket status only (zero phone numbers, notes, or other patients' PII). Records `clinic_memberships` for live zero-PII Realtime updates. |

## Patient Discovery, Sanctuary & Booking RPCs
| Function | Access | Purpose |
|---|---|---|
| `lookup_clinic_by_code(p_clinic_code)` | Authenticated | Exact case-insensitive clinic lookup returning public info + aggregate counts (no PII). |
| `join_clinic(p_clinic_code)` | Authenticated Patient | Upserts `clinic_memberships` and returns sanctuary payload. |
| `get_joined_clinics()` | Authenticated Patient | Lists patient's connected/recent Clinical Sanctuaries with live open/queue status. |
| `get_clinic_sanctuary_state(p_clinic_id, p_date default null)` | Authenticated (joined or owner) | Returns public clinic info, aggregate queue snapshot, and caller's own active appointment + `patients_ahead` + `estimated_wait_minutes`. |
| `book_appointment(p_clinic_id, p_notes default null)` | Authenticated Patient | Row-locked FIFO booking. Validates clinic open, accepting bookings, capacity, no duplicate active booking. Assigns next `queue_number` atomically. |
| `get_patient_appointments(p_filter default 'all')` | Authenticated Patient | Returns only the caller's own appointments with clinic info & live aggregate status. |
