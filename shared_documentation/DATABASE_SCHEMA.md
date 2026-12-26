# CareSeva Lite — Database Schema & Security Design

Database engine: **PostgreSQL 15+ (Supabase)**
Migrations location: `supabase/migrations/`

---

## Entity-Relationship Diagram

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : has
    PROFILES ||--o| DOCTORS : extends
    DOCTORS ||--o{ CLINICS : owns
    CLINICS ||--o{ QUEUE_SESSIONS : runs_daily
    CLINICS ||--o{ APPOINTMENTS : receives
    CLINICS ||--o{ CLINIC_MEMBERSHIPS : joined_by
    PROFILES ||--o{ APPOINTMENTS : books
    PROFILES ||--o{ CLINIC_MEMBERSHIPS : joins
    QUEUE_SESSIONS ||--o{ APPOINTMENTS : contains
    QUEUE_SESSIONS ||--o{ QUEUE_EVENTS : logs
    APPOINTMENTS ||--o{ QUEUE_EVENTS : records

    PROFILES {
        uuid id PK
        text full_name
        text mobile_number UK
        text email
        text role "doctor | patient"
        text gender
        date date_of_birth
        text avatar_url
    }

    DOCTORS {
        uuid id PK
        uuid user_id PK_FK
        text specialization
        text qualification
        text registration_number
        text profile_image
    }

    CLINICS {
        uuid id PK
        uuid doctor_id FK
        text clinic_name
        text clinic_code UK
        text doctor_display_name
        text specialization
        text clinic_address
        text city
        text state
        text pincode
        text contact_number
        time consultation_start_time
        time consultation_end_time
        text_arr working_days
        int average_consultation_duration
        int daily_patient_capacity
        boolean is_open
        boolean is_queue_paused
        boolean is_accepting_bookings
        text timezone
        text share_url
    }

    QUEUE_SESSIONS {
        uuid id PK
        uuid clinic_id FK
        date session_date
        int last_issued_queue_number
        int current_queue_number
        uuid current_appointment_id FK
        int waiting_count
        int completed_count
        int skipped_count
        int cancelled_count
        boolean is_paused
        boolean is_accepting_bookings
        bigint version
    }

    APPOINTMENTS {
        uuid id PK
        uuid clinic_id FK
        uuid patient_id FK "nullable for walk_in"
        uuid queue_session_id FK
        int queue_number
        date appointment_date
        timestamptz booking_timestamp
        text booking_source "online | walk_in"
        uuid registered_by FK "doctor/staff for walk_in"
        text walk_in_name
        text walk_in_mobile
        int walk_in_age
        text walk_in_gender
        text tracking_token UK
        text status "waiting | consulting | completed | skipped | cancelled"
        timestamptz called_at
        timestamptz completed_at
        timestamptz skipped_at
        timestamptz cancelled_at
    }

    CLINIC_MEMBERSHIPS {
        uuid id PK
        uuid clinic_id FK
        uuid patient_id FK
        timestamptz joined_at
        timestamptz last_visited_at
    }

    QUEUE_EVENTS {
        uuid id PK
        uuid clinic_id FK
        uuid queue_session_id FK
        uuid appointment_id FK
        uuid actor_id FK
        text event_type
        jsonb metadata
        timestamptz created_at
    }
```

---

## Critical Integrity Constraints

1. **Globally unique Clinic ID**: `UNIQUE (clinic_code)` on `clinics`, enforced uppercase (`CS-XXXXXX`).
2. **Unique Queue Number per Clinic per Day**: `UNIQUE (clinic_id, appointment_date, queue_number)` on `appointments`.
3. **No Duplicate Active Bookings**:
   ```sql
   CREATE UNIQUE INDEX idx_appointments_unique_active_booking
     ON public.appointments (clinic_id, patient_id, appointment_date)
     WHERE status IN ('waiting', 'consulting', 'skipped');
   ```
4. **At Most One Consulting Patient at a Time**:
   ```sql
   CREATE UNIQUE INDEX idx_appointments_single_consulting
     ON public.appointments (clinic_id, appointment_date)
     WHERE status = 'consulting';
   ```
5. **FIFO Serialization**: `book_appointment` acquires `FOR UPDATE` row lock on the clinic's `queue_sessions` row before incrementing `last_issued_queue_number`. Concurrent bookings serialize cleanly without gaps or duplicates.
6. **Multi-clinic Readiness**: `clinics.doctor_id` is indexed (non-unique), allowing one doctor to own multiple clinics in future iterations.

---

## Row Level Security (RLS) Matrix

| Table | `SELECT` | `INSERT` | `UPDATE` | `DELETE` |
|---|---|---|---|---|
| `profiles` | Self only | Via RPC / self (role enforced) | Self only (cannot alter `role`) | Denied |
| `doctors` | Self (and doctor's own clinic views via RPC) | Self only (doctor role) | Self only | Denied |
| `clinics` | Owning doctor, or patients with row in `clinic_memberships` | Via `create_clinic` RPC | Owning doctor (non-code fields) or RPC | Denied |
| `queue_sessions` | Owning doctor, or patients with row in `clinic_memberships` (no PII columns!) | Via RPC only | Via RPC only | Denied |
| `appointments` | Owning patient (`patient_id = auth.uid()`) or owning doctor | Via `book_appointment` RPC only | Via RPC only | Denied |
| `clinic_memberships` | Owning patient or owning doctor | Via `join_clinic` / `book_appointment` RPC | Via RPC | Owning patient (leave clinic) |
| `queue_events` | Owning doctor only | Via RPC only | Denied | Denied |
| `storage.objects` (`doctor-avatars`) | Public read | Authenticated owner (`folder = auth.uid()`) | Authenticated owner | Authenticated owner |

---

## Estimated Wait Time Formula

```text
patients_ahead = count of active waiting appointments with queue_number < my_queue_number
                 + (1 if another patient is currently consulting else 0)
estimated_wait_minutes = patients_ahead * clinic.average_consultation_duration
```

- When the patient is currently `consulting`: `patients_ahead = 0`, `estimated_wait_minutes = 0`.
- When the patient has **not** booked yet: `patients_ahead = waiting_count + (1 if someone consulting else 0)`.
- UI always displays `"~X min (approximate)"` and notes that actual duration may vary.
