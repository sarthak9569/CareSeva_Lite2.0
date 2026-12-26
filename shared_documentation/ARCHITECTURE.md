# CareSeva Lite — System Architecture

## 1. Product Vision

> **A patient should not have to physically stand in a clinic just to know their turn.**

CareSeva Lite is a two-sided digital clinic and live patient queue management ecosystem built for independent doctors, private clinics, and small healthcare practices (India-first UX).

- **CareSeva Doctor**: Register → Create Clinic → Generate Clinic ID / QR / Link → Manage Live Queue.
- **CareSeva Patient**: Open App → Enter Clinic ID / Scan QR / Open Link → Enter Clinical Sanctuary → Book Appointment → Track Live Queue.

---

## 2. Repository & Package Layout

```text
CareSeva_Lite/
├── packages/
│   └── careseva_core/            # Shared Flutter package (design system, theme, widgets, config, validators, models, realtime helpers)
├── careseva_doctor/              # Independent Flutter mobile app for Doctors & clinic admins
├── careseva_patient/             # Independent Flutter mobile app for Patients
├── supabase/
│   ├── config.toml               # Local Supabase CLI config
│   ├── migrations/
│   │   ├── 20261222000001_initial_schema.sql
│   │   ├── 20261222000002_rls_policies.sql
│   │   ├── 20261222000003_rpc_functions.sql
│   │   └── 20261222000004_realtime_and_storage.sql
│   ├── seed.sql                  # Optional dev seed (disabled by default in prod)
│   └── tests/
│       └── queue_logic_test.sql  # SQL verification tests for invariants & concurrency rules
├── shared_documentation/
│   ├── ARCHITECTURE.md
│   ├── DATABASE_SCHEMA.md
│   ├── WIREFRAMES.md
│   ├── API_RPC_REFERENCE.md
│   └── SETUP_GUIDE.md
└── README.md
```

### Why `packages/careseva_core`?
Both `careseva_doctor` and `careseva_patient` are completely independent Flutter apps (separate `pubspec.yaml`, bundle IDs, navigation trees, and entrypoints). They share `careseva_core` via a local path dependency strictly for:
1. Shared Material 3 Design System (brand tokens, typography, card styles, status badges, buttons, empty/error/skeleton states).
2. Environment configuration (`--dart-define` Supabase URL & anon key — never service-role keys).
3. Common DTOs, date/time/wait-time formatters, clinic code parsers, deep-link URI parser, and safe error mapping.
4. Reusable Realtime connection-status banner and queue metric widgets.

No doctor-only operational screens leak into the patient app, and no duplicate business logic lives in either app.

---

## 3. Clean Architecture Per App

Each Flutter app follows feature-first Clean Architecture:

```text
lib/
├── main.dart
├── app.dart
├── core/
│   ├── router/                   # GoRouter routes, auth & onboarding redirects, deep links
│   └── providers/                # Supabase client, session, connectivity & realtime providers
└── features/
    └── <feature>/
        ├── data/                 # Remote datasource (Supabase RPC / queries) & repository impl
        ├── domain/               # Entities & repository interface (where non-trivial)
        └── presentation/         # Riverpod controllers/notifiers, screens, reusable widgets
```

- **State Management**: Riverpod (`flutter_riverpod`) with `AsyncValue` for loading/error/data states.
- **Navigation**: GoRouter (`go_router`) with reactive redirect guards based on auth + profile completion + clinic setup (doctor).
- **Backend Communication**: Official `supabase_flutter` SDK. Every state-mutating queue or booking operation invokes a transactional PostgreSQL RPC (`SECURITY DEFINER`) rather than direct table updates.

---

## 4. High-Level Data & Realtime Flow

```mermaid
flowchart LR
    D["CareSeva Doctor App"]
    P["CareSeva Patient App"]
    AUTH["Supabase Auth (Phone OTP)"]
    RPC["PostgreSQL RPCs (Transactional + Row Locks)"]
    DB[("PostgreSQL + RLS")]
    RT["Supabase Realtime"]
    ST["Supabase Storage (Avatars)"]

    D --> AUTH
    P --> AUTH
    D --> RPC
    P --> RPC
    RPC --> DB
    DB --> RT
    RT -- "queue_sessions (aggregate, no PII)" --> P
    RT -- "appointments (own row only)" --> P
    RT -- "queue_sessions + appointments (owned clinic)" --> D
    D --> ST
```

### Realtime Synchronization Strategy
- **Never leak PII on Realtime channels**: Patients subscribe to `queue_sessions` filtered by `clinic_id=eq.<id>` (contains only aggregate counts, `current_queue_number`, `is_paused`, `is_accepting_bookings`, `version`).
- Patients also subscribe to their own row in `appointments` filtered by `patient_id=eq.<auth.uid()>`.
- **Signal-and-Refetch pattern**: Realtime events act as invalidation signals; the Riverpod provider debounces rapid bursts (200 ms) and calls `get_clinic_sanctuary_state` (patient) or `get_doctor_dashboard` / `get_doctor_queue_list` (doctor) to guarantee authoritative consistency.
- **Lifecycle safety**: Subscriptions are created inside auto-disposed providers scoped to the active clinic/session and explicitly unsubscribed in `ref.onDispose`, preventing duplicate subscriptions or memory leaks.
- **Stale / Reconnect handling**: Realtime channel status (`subscribed`, `timedOut`, `closed`, `channelError`) surfaces a clear banner on both apps so users never see silently stale data. App resume refreshes state immediately.

---

## 5. Security Architecture

| Concern | Mitigation |
|---|---|
| Service-role key exposure | Only `SUPABASE_URL` and `SUPABASE_ANON_KEY` are passed via `--dart-define`. Service-role key is strictly forbidden in client apps. |
| Role escalation | `profiles.role` cannot be updated by clients via RLS (`WITH CHECK` + RPC lock). |
| Queue number tampering | Clients have zero direct `INSERT`/`UPDATE`/`DELETE` rights on `appointments` or `queue_sessions` status/queue fields. All mutations run inside RPCs. |
| Race conditions / double booking | `SELECT ... FOR UPDATE` on `queue_sessions` + partial unique index for active patient booking per clinic/date + partial unique index guaranteeing max 1 `consulting` patient per clinic/date. |
| Cross-clinic data leakage | Every doctor RPC checks `clinics.doctor_id -> doctors.user_id = auth.uid()`. Patients can never list other patients' appointments or personal details. |
| Clinic directory scraping | Direct `SELECT` on `clinics` is restricted to owning doctor and joined patients. Exact code lookup happens through `lookup_clinic_by_code` RPC. |
| Offline/stale UX | Explicit Realtime connection status indicator, last-synced timestamp, manual retry button, and automatic re-sync on app foregrounding. |

---

## 6. Deep Linking & QR Codes

Every clinic automatically receives:
- **Clinic ID (`clinic_code`)**: `CS-XXXXXX` (uppercase, unambiguous characters omitting `0`, `O`, `1`, `I`).
- **Deep Link URI**: `careseva://clinic/CS-XXXXXX`
- **Shareable Web URL**: `https://careseva.app/c/CS-XXXXXX` (configurable via `CLINIC_SHARE_BASE_URL` dart-define)
- **QR Code Payload**: Encodes the shareable URL (`https://careseva.app/c/CS-XXXXXX`). The patient app's QR parser accepts raw `CS-XXXXXX` codes, `careseva://clinic/<code>` URIs, and `https://.../c/<code>` URLs.

---

## 7. Development Milestones

| Phase | Scope | Exit Criteria |
|---|---|---|
| **Phase 1: Foundation** | Monorepo layout, `careseva_core` design system & Supabase config, SQL migrations (schema, RLS, RPCs, realtime, storage), SQL tests | Migrations linted & consistent; shared package compiles and analyzes cleanly |
| **Phase 2: CareSeva Doctor** | Auth + OTP, doctor profile setup, clinic creation with auto ID/QR/link, dashboard, live queue controls, appointments, clinic profile & settings | Complete navigation, real Supabase integration, zero mock fallback |
| **Phase 3: CareSeva Patient** | Auth + OTP, home (Enter Clinic ID / Scan QR / recent sanctuaries), Clinical Sanctuary, transactional booking, confirmation, live queue tracking, history, profile | Complete navigation, real Supabase integration, deep-link routing |
| **Phase 4: Backend Integration & Hardening** | Realtime lifecycle, reconnect/stale banner, error mapping, concurrency guarantees, RLS audit | All RPC contracts match client calls exactly; no duplicate business logic |
| **Phase 5: Verification & Polish** | `dart analyze`, `flutter test`, build checks, test matrix documentation | Verified analyzer/tests; remaining Supabase live-env steps clearly documented |
