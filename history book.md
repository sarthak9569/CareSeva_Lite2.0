# CareSeva Lite — Project History Book

This file tracks every task, decision, action, bug fix, and verification result across **CareSeva Lite** (`careseva_doctor`, `careseva_patient`, `packages/careseva_core`, and `supabase`).

> **Working Agreement**
> Before executing any new task:
> 1. Provide a clear **Implementation Plan**.
> 2. Wait until the user explicitly replies **"proceed"** (or approves).
> 3. Execute the task, verify it, and append a new entry to this history book.

---

## Project Snapshot

- **Brand**: CareSeva Lite
- **Stack**: Flutter 3.44.8 / Dart 3.12.2, Material 3, Riverpod, GoRouter, Supabase (`supabase_flutter` 2.18.5, PostgreSQL, Auth Phone OTP, Realtime, RLS, Storage)
- **Supabase Region**: `South Asia (Mumbai)`
- **Supabase Project Ref**: `ywhydzquzdtudbauzdua`
- **Target Device Tested**: `motorola edge 40 neo` (`ZD222KXXX9`, Android 15 / API 35)

---

## Chronological Log

### 1. Workspace Inspection & Toolchain Check
- **Date**: 2026-12-22
- **Task**: Inspect workspace and installed SDKs before writing code.
- **Actions**:
  - Confirmed `c:\Users\me\StudioProjects\CareSeva_Lite` was empty.
  - Verified Flutter **3.44.8** / Dart **3.12.2** installed at `C:\Development\Flutter\flutter_windows_3.44.8-stable\flutter\bin`.
  - Confirmed `supabase` and `psql` CLIs were not installed locally.
  - Noted Flutter commands must run outside the sandbox on this machine.

### 2. Architecture, Schema & Wireframe Documentation
- **Date**: 2026-12-22
- **Task**: Document system architecture, database schema, RLS rules, wireframes, and RPC contracts.
- **Actions**:
  - Created `shared_documentation/ARCHITECTURE.md`
  - Created `shared_documentation/DATABASE_SCHEMA.md`
  - Created `shared_documentation/WIREFRAMES.md`
  - Created `shared_documentation/API_RPC_REFERENCE.md`
  - Created `shared_documentation/SETUP_GUIDE.md`
  - Created `README.md` and `.env.example`

### 3. Supabase Backend Schema, RLS, RPCs & Realtime
- **Date**: 2026-12-22
- **Task**: Build secure, transactional PostgreSQL backend migrations and invariant tests.
- **Actions**:
  - Created `supabase/config.toml`
  - Created `supabase/migrations/20261222000001_initial_schema.sql` (`profiles` with immutable role trigger, `doctors`, `clinics` multi-clinic ready, zero-PII aggregate `queue_sessions`, `appointments` with partial unique indexes for no duplicate active bookings and max 1 `consulting` patient per clinic/day, `clinic_memberships`, `queue_events`).
  - Created `supabase/migrations/20261222000002_rls_policies.sql` (RLS enabled on all tables, `SECURITY DEFINER` helpers `is_clinic_owner`/`is_clinic_member`, direct client writes revoked on queue/appointment/event tables).
  - Created `supabase/migrations/20261222000003_rpc_functions.sql` (row-locked transactional RPCs for profile onboarding, unique `CS-XXXXXX` clinic creation, open/pause/accepting toggles, FIFO booking, call next, complete, skip, recall, cancel, doctor dashboard/queue/appointments, and patient discovery/sanctuary/history).
  - Created `supabase/migrations/20261222000004_realtime_and_storage.sql` (idempotent `supabase_realtime` publication for `queue_sessions` and `appointments`, `replica identity full`, and owner-scoped `doctor-avatars` Storage bucket).
  - Created `supabase/seed.sql` (placeholder, no hardcoded mock clinic data).
  - Created `supabase/tests/queue_logic_test.sql` (rollback-safe invariant test script).

### 4. Shared Core Package (`packages/careseva_core`)
- **Date**: 2026-12-22
- **Task**: Build shared Material 3 design system, config, models, validators, formatters, and reusable widgets.
- **Actions**:
  - Created `pubspec.yaml`, `analysis_options.yaml`, `lib/careseva_core.dart`.
  - Added `SupabaseConfig` (fails loudly with `MissingSupabaseConfigApp` when `--dart-define` keys are missing).
  - Added `CareSevaColors` and `CareSevaTheme` (updated to `CardThemeData` and `DialogThemeData` for Flutter 3.44).
  - Added enums, DTO models, `ClinicCodeParser`, `CareSevaFormatters`, `CareSevaErrorMapper`, `CareSevaValidators`.
  - Added widgets: `StatusBadge`, `LiveStatusDot`, `RealtimeConnectionBanner`, `SkeletonBox`, `DashboardSkeleton`, `EmptyStateView`, `ErrorStateView`, `MissingSupabaseConfigApp`, `MetricCard`, `CareSevaBrandMark`, `PrimaryActionButton`.
  - Added tests: `test/careseva_core_test.dart`, `test/models_test.dart`, `test/widgets_test.dart`.

### 5. CareSeva Doctor Application (`careseva_doctor`)
- **Date**: 2026-12-22
- **Task**: Build the Doctor & Clinic Administrator Flutter app.
- **Actions**:
  - Created `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`, `lib/app.dart` (lifecycle resume refresh).
  - Added `DoctorAuthRepository`, `DoctorClinicRepository`, Riverpod providers with `DoctorQueueRealtimeNotifier` (debounced signal-and-refetch + explicit channel cleanup).
  - Added `GoRouter` setup (`doctor_router.dart`) using `ChangeNotifier` `refreshListenable` so profile refreshes don't reset navigation.
  - Built screens: Splash, Login, OTP Verification, Doctor Profile Setup/Edit (with avatar upload), Clinic Create/Settings (`ClinicFormWidget`), Clinic QR & Share (`qr_flutter` + `share_plus`), Clinic Profile, Dashboard, Live Queue (`queue_action_helpers.dart`), and Appointments.

### 6. CareSeva Patient Application (`careseva_patient`)
- **Date**: 2026-12-22
- **Task**: Build the Patient & Clinical Sanctuary Flutter app.
- **Actions**:
  - Created `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`, `lib/app.dart` (`app_links` deep-link handling + lifecycle resume refresh).
  - Added `PatientAuthRepository`, `PatientClinicRepository`, Riverpod providers with `PatientSanctuaryRealtimeNotifier` (subscribes to zero-PII `queue_sessions` + own `appointments` only).
  - Added `GoRouter` setup (`patient_router.dart`) using `ChangeNotifier` `refreshListenable`.
  - Built screens: Splash, Login, OTP Verification, Patient Profile Setup/Edit, Profile, Home, Enter Clinic ID, QR Scanner (`mobile_scanner`), Clinical Sanctuary, Booking Confirmation, Live Queue Tracking, and My Appointments.

### 7. Dependency Resolution, Lint Fixes & Core Test Verification
- **Date**: 2026-12-22
- **Task**: Resolve dependencies, run static analysis, and pass unit/widget tests.
- **Actions**:
  - Ran `flutter pub get` cleanly across `careseva_core`, `careseva_doctor`, and `careseva_patient`.
  - Fixed `analysis_options.yaml` include path (`package:flutter_lints/flutter.yaml`) in all 3 packages.
  - Updated `Supabase.initialize` in both `main.dart` files from deprecated `anonKey` to `publishableKey`.
  - Added missing `const` keywords in `clinic_form_fields.dart`.
  - Removed unnecessary library name in `careseva_core.dart` and redundant interpolation in `clinic_profile_screen.dart`.
  - Fixed bottom overflow caught by widget test in `MissingSupabaseConfigApp` by wrapping content in `SingleChildScrollView`.
- **Verification**:
  - `careseva_core`: `flutter analyze` → **0 issues**, `flutter test` → **10/10 passed**.
  - `careseva_doctor`: `flutter analyze` → **0 issues**.
  - `careseva_patient`: `flutter analyze` → **0 issues**.

### 8. Android Platform Generation & Manifest Configuration
- **Date**: 2026-12-22
- **Task**: Resolve missing `android/AndroidManifest.xml` error when USB debugging in Android Studio.
- **Actions**:
  - Generated `android/` folders for both apps via `flutter create --platforms=android --org com.careseva ...`.
  - Updated `careseva_patient/android/app/src/main/AndroidManifest.xml`: label `CareSeva Patient`, `INTERNET` + `CAMERA` permissions, `careseva://clinic` deep-link intent filter, `tel:` query support.
  - Updated `careseva_doctor/android/app/src/main/AndroidManifest.xml`: label `CareSeva Doctor`, `INTERNET` permission.
  - Replaced boilerplate `test/widget_test.dart` in both apps with smoke tests rendering `MissingSupabaseConfigApp`.
- **Verification**:
  - `careseva_patient`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - `careseva_doctor`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.

### 9. Supabase Project Setup & Phone Test OTP Configuration
- **Date**: 2026-12-22
- **Task**: Stand up live Supabase project and configure Phone OTP for testing.
- **Actions**:
  - Created project `careseva-lite` in `South Asia (Mumbai)` with Data API and RLS enabled.
  - Ran all 4 SQL migrations in order via Supabase SQL Editor (`Success. No rows returned.`).
  - Confirmed `supabase_realtime` publication includes `2 tables` (`queue_sessions`, `appointments`).
  - Configured Phone Auth with placeholder Twilio values and test OTPs.
  - Diagnosed Twilio `20003` error: Test Phone Numbers lacked the `91` country code prefix.
  - Corrected format to `919900000001=123456,919900000002=123456` (and advised extending `Test OTPs Valid Until` date).
  - Clarified `SUPABASE_URL` must be the base project URL (`https://ywhydzquzdtudbauzdua.supabase.co`, without `/rest/v1/`).

### 10. Android Studio Run Configs & Device Installation
- **Date**: 2026-12-22
- **Task**: Preconfigure `--dart-define` args and install both apps on USB phone.
- **Actions**:
  - Updated `careseva_patient/.idea/runConfigurations/main_dart.xml` and `careseva_doctor/.idea/runConfigurations/main_dart.xml` with `SUPABASE_URL` and `SUPABASE_ANON_KEY` (publishable key only).
  - Built debug APK and installed **CareSeva Patient** on `ZD222KXXX9` (`motorola edge 40 neo`).
  - Built debug APK and installed **CareSeva Doctor** on `ZD222KXXX9`.

### 11. Doctor Queue Showing `0` Investigation & Duplicate Clinic Cleanup
- **Date**: 2026-12-22
- **Task**: Diagnose why Patient showed `#01 Waiting` in `lokesh dentals` while Doctor showed `Waiting 0` even after pull-to-refresh.
- **Actions**:
  - Verified `supabase_realtime` publication had both tables enabled.
  - Ran diagnostic SQL query in Supabase SQL Editor.
  - **Root cause**: Two duplicate clinics both named `lokesh dentals` existed — `CS-3M83HW` (first, shown by Doctor) and `CS-3LQS5M` (second, joined & booked by Patient).
  - Provided and ran safe SQL delete removing only the empty duplicate clinic (`not exists` appointment check).

### 12. Permanent Duplicate-Clinic Guard & Multi-Clinic Switcher
- **Date**: 2026-12-22
- **Task**: Prevent duplicate clinic creation and expose clinic switching when a doctor owns multiple clinics.
- **Actions**:
  - `careseva_doctor/lib/features/clinic/presentation/clinic_create_screen.dart`: added `_created` double-tap/re-entry guard; replaced `ref.refresh` with `ref.invalidate` + `await ref.read(doctorAccountProvider.future)`.
  - `careseva_doctor/lib/core/router/doctor_router.dart`: redirect `/clinic/create` to `/dashboard` if `account.hasClinic` unless `?add=true`.
  - `careseva_doctor/lib/features/clinic/presentation/clinic_profile_screen.dart`: added **Switch Active Clinic** card when `account.clinics.length > 1`.
- **Verification**:
  - `careseva_doctor`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - Debug APK built before final `unused_result` lint fix; phone was unplugged during install step.

### 13. Booking Bottom-Sheet Red-Screen Crash Fix
- **Date**: 2026-12-23
- **Task**: Fix red assertion screen (`'_dependents.isEmpty': is not true`) flashing before appointment booking confirmation.
- **Actions**:
  - **Root cause**: `TextEditingController.dispose()` was called immediately after `showModalBottomSheet` / `showDialog` resolved, while the exit animation was still mounting the `TextField`.
  - `careseva_patient/lib/features/sanctuary/presentation/clinical_sanctuary_screen.dart`: extracted `_BookingConfirmationSheet` (`StatefulWidget`) disposing `_notesCtrl` in `State.dispose()`.
  - `careseva_doctor/lib/features/queue/presentation/queue_action_helpers.dart`: extracted `_CancelReasonDialog` (`StatefulWidget`) disposing `_reasonCtrl` in `State.dispose()`.
  - Audited all other `TextEditingController` usages across both apps — all are owned by `State` classes.
- **Verification**:
  - `careseva_patient`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - `careseva_doctor`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - Pending: reconnect phone over USB to reinstall updated APKs.

### 14. Created Project History Book & Plan-First Workflow Rule
- **Date**: 2026-12-23
- **Task**: Create `history book.md` tracking all tasks/actions and commit to presenting an implementation plan before every task (waiting for explicit "proceed").
- **Actions**:
  - Created `history book.md` at workspace root with full chronological log of tasks 1–14.

### 15. Walk-in Patient Registration & Unified Queue Ticket Tracking
- **Date**: 2026-12-23
- **Task**: Implement full Walk-in Patient Registration sharing the exact same atomic queue as online bookings, with QR-based limited ticket tracking.
- **Actions**:
  - Presented Implementation Plan and waited for explicit `"proceed"` approval.
  - **Supabase**: Created `supabase/migrations/20261223000001_walk_in_registration.sql`:
    - Made `appointments.patient_id` nullable; added `booking_source`, `registered_by`, `walk_in_name`, `walk_in_mobile`, `walk_in_age`, `walk_in_gender`, and unique `tracking_token` with strict integrity `CHECK` constraint (`online` requires `patient_id`; `walk_in` requires `patient_id IS NULL`, name, and `registered_by`).
    - Updated `idx_appointments_unique_active_booking` with `AND patient_id IS NOT NULL`.
    - Added transactional `register_walk_in_patient` RPC using identical `clinics FOR SHARE` + `queue_sessions FOR UPDATE` locks as `book_appointment`.
    - Added `track_walk_in_by_token` RPC returning zero-PII-leak ticket & aggregate queue status and recording `clinic_memberships` for live Realtime updates.
    - Hardened `cancel_appointment` with `IS DISTINCT FROM` null-safety check.
    - Updated `get_doctor_dashboard`, `get_doctor_queue_list`, and `get_doctor_appointments` to `LEFT JOIN public.profiles` and include `booking_source`, age, gender, and `tracking_token`.
    - Extended `supabase/tests/queue_logic_test.sql` with interleaved walk-in invariants.
  - **Shared Core (`packages/careseva_core`)**:
    - Added `BookingSource` enum, `SupabaseConfig.trackingBaseUrl`, `TrackingTokenParser`, `optionalIndianMobile`/`optionalAge` validators, `WalkInTicket` & `WalkInTrackingState` DTOs, extended `DoctorQueueEntry`, and `BookingSourceBadge` widget.
    - Added `test/walk_in_test.dart`.
  - **CareSeva Doctor (`careseva_doctor`)**:
    - Added `registerWalkInPatient` in `DoctorClinicRepository`.
    - Created `WalkInRegistrationScreen` (`/queue/walk-in`) and `WalkInTicketScreen` (`/queue/walk-in/ticket` with QR code, Share Ticket, Copy Link).
    - Added prominent **Add Walk-in Patient** buttons on Dashboard and Live Queue screens.
    - Added `BookingSourceBadge` (`Online Booking` / `Walk-in Registration`) on Dashboard, Live Queue, Appointments, and Entry Details sheet (plus **View Walk-in Ticket & QR** action for walk-ins).
  - **CareSeva Patient (`careseva_patient`)**:
    - Added `trackWalkInByToken` in `PatientClinicRepository` and `walkInTrackingProvider` (auto-refreshed by `queue_sessions` Realtime).
    - Created `WalkInTrackingScreen` (`/track-token/:token`).
    - Updated `QrScannerScreen`, `app.dart` (`app_links`), and `AndroidManifest.xml` (`careseva://track`) to handle both Clinic ID and Walk-in Ticket QR codes.
  - **Docs**: Updated `shared_documentation/API_RPC_REFERENCE.md` and `shared_documentation/DATABASE_SCHEMA.md`.
- **Verification**:
  - `packages/careseva_core`: `flutter analyze` → **0 issues**, `flutter test` → **15/15 passed**.
  - `careseva_doctor`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - `careseva_patient`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.

### 16. Production Readiness Audit & Hardening (Phases 1–10)
- **Date**: 2026-12-26
- **Task**: Audit entire CareSeva Lite ecosystem and harden database queue engine, RBAC, state machine, Realtime reliability, QR/tracking security, error handling, tests, and deployment readiness.
- **Actions**:
  - Completed read-only Phase 1 audit and drafted `production_readiness_plan.md` artifact; waited for user approval before executing.
  - **Supabase Migrations (006–009, additive & non-destructive)**:
    - `20261226000001_queue_engine_hardening.sql`: `idempotency_keys` table, `clinics.last_opened_date` + stale-open midnight rollover guard, shared `_allocate_next_queue_slot()` helper.
    - `20261226000002_rbac_and_permissions.sql`: `clinic_staff` (`owner`, `doctor`, `receptionist`) with owner backfill + insert trigger, `platform_admins`, `has_clinic_role` / `get_clinic_role` / `is_platform_admin` / `_assert_clinic_role`, updated RLS policies, staff management RPCs, `admin_get_platform_stats()`.
    - `20261226000003_state_machine_and_audit.sql`: `queue_events` extended (`actor_role`, `previous_status`, `new_status`) + append-only immutability trigger, `appointments` valid status transition trigger, RBAC role enforcement across queue RPCs, optional `p_expected_version` optimistic concurrency check on `doctor_call_next_patient`.
    - `20261226000004_tracking_security_and_privs.sql`: SHA-256 `tracking_token_hash` (plaintext tokens migrated & wiped), 24h expiry, revocation (`revoke_walk_in_tracking_token`) & rotation (`rotate_walk_in_tracking_token`), `rpc_rate_limits` sliding-window limiter (`30/min` tracking, `20/min` lookup), idempotent `book_appointment` & `register_walk_in_patient`, `delete_my_account()` anonymization RPC, and explicit `REVOKE ALL ... FROM PUBLIC, anon` + `GRANT EXECUTE ... TO authenticated` across all 31 client RPCs.
  - **Shared Core (`packages/careseva_core`)**:
    - Added `ClinicRole` enum & capability flags, `Legal`/`Monitoring` env configs, `CareSevaErrorMapper` DB-leak sanitization & auth-expiry detection, `IdempotencyKeyGenerator` (CSPRNG UUID v4), `CareSevaNetwork.withTimeout` (15s), privacy-redacting `AppLogger`, `LastSyncedIndicator`, `ClinicStaffMember`, and `hasActiveTrackingToken` metadata.
    - Added `test/hardening_test.dart`.
  - **CareSeva Doctor (`careseva_doctor`)**:
    - Added idempotency key on walk-in form, `doctorActionInFlightProvider` double-tap lock, optimistic `expectedVersion` on Call Next, `LastSyncedIndicator`, Realtime exponential-backoff reconnect + 15s fallback polling, offline paper-queue clipboard snapshot, `StaffManagementScreen` (`/clinic/staff`, Owner only), QR Revoke/New QR controls, and Privacy/Terms/Delete Account actions.
  - **CareSeva Patient (`careseva_patient`)**:
    - Added persistent `_bookingIdempotencyKey` across retries until success, RPC timeouts, auth-expiry sign-out, Realtime exponential-backoff reconnect + 15s fallback polling, scoped `walkInTrackingProvider` invalidation, `LastSyncedIndicator`, and Privacy/Terms/Delete Account actions.
  - **Tests & Deployment Readiness**:
    - Created `supabase/tests/production_hardening_test.sql` and `supabase/tests/concurrency_stress_test.mjs` (50 concurrent online + walk-in requests + retry check).
    - Created root `.gitignore`, `.env.{dev,staging,prod}.example`, and `shared_documentation/PRODUCTION_DEPLOYMENT.md`.
    - Updated both `android/app/build.gradle.kts` files to load release signing from gitignored `android/key.properties`.
- **Verification**:
  - `packages/careseva_core`: `flutter analyze` → **0 issues**, `flutter test` → **21/21 passed**.
  - `careseva_doctor`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - `careseva_patient`: `flutter analyze` → **0 issues**, `flutter test` → **1/1 passed**.
  - Note: live SQL execution & 50-concurrent test harness were NOT run against a live DB because `supabase`/`psql` CLIs are not installed locally and no staging DB was provided.

### 17. Git Repository Push, Local Env Cleanup & Hardened Debug APK Builds
- **Date**: 2026-12-26
- **Task**: Push CareSeva Lite to GitHub, confirm Supabase migrations applied, and build updated Patient & Doctor debug APKs.
- **Actions**:
  - Updated `.gitignore` to also exclude `**/.idea/runConfigurations/`.
  - Moved local Supabase URL & publishable key out of `.env.example` into gitignored `.env.dev.local` and restored placeholder values in `.env.example`.
  - Initialized Git (`main`), added remote `https://github.com/sarthak9569/CareSeva_Lite2.0.git`, verified zero `sb_secret` / `service_role` keys staged, committed `e2b6c70` (149 files), and pushed `main -> main`.
  - Built **CareSeva Patient** debug APK (`74.2s`) and **CareSeva Doctor** debug APK (`53.0s`) via `--dart-define-from-file=../.env.dev.local`.
  - User confirmed Supabase migrations applied.
  - Note: no Android device was connected over USB during build; APKs are ready to install.

### 18. Next-in-Line Alert Notification (`careseva_patient`)
- **Date**: 2026-12-26
- **Task**: Alert the patient with a notification when the number just before theirs is called.
- **Actions**:
  - Presented Implementation Plan and waited for explicit `"proceed"` approval.
  - Added `flutter_local_notifications` and direct `shared_preferences` dependency in `careseva_patient/pubspec.yaml`.
  - Updated `careseva_patient/android/app/src/main/AndroidManifest.xml` (`POST_NOTIFICATIONS`, `VIBRATE`) and `careseva_patient/android/app/build.gradle.kts` (`isCoreLibraryDesugaringEnabled = true` + `desugar_jdk_libs:2.1.4`).
  - Created `careseva_patient/lib/core/services/queue_alert_service.dart` with pure `QueueAlertEvaluator` (`status == waiting && patientsAhead == 1 && isSomeoneConsulting == true`, handling skipped/cancelled gaps cleanly) and `QueueAlertService` (high-importance Android notification channel, haptic feedback, persisted deduplication keys in `SharedPreferences` capped at 100 entries).
  - Wired initialization and cross-tab active-appointment Realtime watching in `careseva_patient/lib/app.dart` and `patient_providers.dart` (supports both online bookings and walk-in QR tickets).
  - Created `careseva_patient/lib/core/widgets/next_in_line_banner.dart` and added it to `ClinicalSanctuaryScreen`, `LiveQueueTrackingScreen`, and `WalkInTrackingScreen`.
  - Added unit tests in `careseva_patient/test/queue_alert_test.dart`.
- **Verification**:
  - `careseva_patient`: `flutter analyze` → **0 issues**, `flutter test` → **5/5 passed**.
  - Rebuilt `careseva_patient/build/app/outputs/flutter-apk/app-debug.apk` (`148.3s`).
  - Note: local notifications fire while app is open/alive in background; killed-app push delivery requires FCM + Supabase Edge Function webhook in a future phase.

---

## Pending / Next Items

- [ ] Plug in phone via USB and install both freshly built APKs (`flutter install --debug` in each app folder, or press **Run** in Android Studio).
- [ ] Run end-to-end live verification on phone: online booking (no red screen), walk-in registration + unified numbering, walk-in QR tracking + revoke/new QR, RBAC staff management, manual fallback copy, Realtime updates.
- [ ] Run `supabase/tests/concurrency_stress_test.mjs` (Node.js 24.7.0 available locally) against a staging Supabase project to verify 50 simultaneous online + walk-in requests.
- [ ] Production prerequisites: live SMS provider (Twilio/MSG91), remove test OTPs, Android release keystore (`android/key.properties`), hosted Privacy Policy/Terms URLs, `/.well-known/assetlinks.json`, Sentry/Crashlytics DSN wiring.
