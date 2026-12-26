-- CareSeva Lite — Migration 001: Core Schema, Constraints & Indexes
-- Engine: PostgreSQL 15+ (Supabase)

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- Shared trigger helper: updated_at
-- ---------------------------------------------------------------------------
create or replace function public.handle_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Table: profiles
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(trim(full_name)) >= 2),
  mobile_number text not null unique check (char_length(trim(mobile_number)) >= 10),
  email text,
  role text not null check (role in ('doctor', 'patient')),
  gender text check (gender is null or gender in ('male', 'female', 'other', 'prefer_not_to_say')),
  date_of_birth date,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function public.handle_updated_at();

-- Prevent direct role escalation via UPDATE
create or replace function public.prevent_profile_role_change()
returns trigger
language plpgsql
as $$
begin
  if new.role is distinct from old.role then
    raise exception 'Profile role cannot be changed once assigned.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger trg_profiles_immutable_role
  before update of role on public.profiles
  for each row execute function public.prevent_profile_role_change();

-- ---------------------------------------------------------------------------
-- Table: doctors
-- ---------------------------------------------------------------------------
create table if not exists public.doctors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  specialization text not null check (char_length(trim(specialization)) >= 2),
  qualification text,
  registration_number text,
  profile_image text,
  bio text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger trg_doctors_updated_at
  before update on public.doctors
  for each row execute function public.handle_updated_at();

-- ---------------------------------------------------------------------------
-- Table: clinics (non-unique doctor_id so multi-clinic support is built in)
-- ---------------------------------------------------------------------------
create table if not exists public.clinics (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors(id) on delete cascade,
  clinic_name text not null check (char_length(trim(clinic_name)) >= 2),
  clinic_code text not null unique check (clinic_code ~ '^CS-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{6}$'),
  doctor_display_name text not null check (char_length(trim(doctor_display_name)) >= 2),
  specialization text not null check (char_length(trim(specialization)) >= 2),
  clinic_address text not null check (char_length(trim(clinic_address)) >= 5),
  city text not null check (char_length(trim(city)) >= 2),
  state text not null check (char_length(trim(state)) >= 2),
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  contact_number text not null check (char_length(trim(contact_number)) >= 10),
  consultation_start_time time not null,
  consultation_end_time time not null,
  working_days text[] not null default array['mon','tue','wed','thu','fri','sat'],
  average_consultation_duration integer not null default 10
    check (average_consultation_duration between 1 and 120),
  daily_patient_capacity integer not null default 40
    check (daily_patient_capacity between 1 and 500),
  is_open boolean not null default false,
  is_queue_paused boolean not null default false,
  is_accepting_bookings boolean not null default true,
  timezone text not null default 'Asia/Kolkata',
  share_url text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint chk_clinic_hours check (consultation_end_time > consultation_start_time),
  constraint chk_working_days_nonempty check (coalesce(array_length(working_days, 1), 0) >= 1)
);

create index if not exists idx_clinics_doctor_id on public.clinics(doctor_id);
create index if not exists idx_clinics_code_upper on public.clinics(upper(clinic_code));

create trigger trg_clinics_updated_at
  before update on public.clinics
  for each row execute function public.handle_updated_at();

-- ---------------------------------------------------------------------------
-- Table: queue_sessions (aggregate, zero-PII daily queue state per clinic)
-- Safe for patients to subscribe to via Supabase Realtime.
-- ---------------------------------------------------------------------------
create table if not exists public.queue_sessions (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  session_date date not null,
  last_issued_queue_number integer not null default 0 check (last_issued_queue_number >= 0),
  current_queue_number integer not null default 0 check (current_queue_number >= 0),
  current_appointment_id uuid,
  waiting_count integer not null default 0 check (waiting_count >= 0),
  completed_count integer not null default 0 check (completed_count >= 0),
  skipped_count integer not null default 0 check (skipped_count >= 0),
  cancelled_count integer not null default 0 check (cancelled_count >= 0),
  is_clinic_open boolean not null default false,
  is_paused boolean not null default false,
  is_accepting_bookings boolean not null default true,
  version bigint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (clinic_id, session_date)
);

create index if not exists idx_queue_sessions_clinic_date
  on public.queue_sessions(clinic_id, session_date desc);

create trigger trg_queue_sessions_updated_at
  before update on public.queue_sessions
  for each row execute function public.handle_updated_at();

-- ---------------------------------------------------------------------------
-- Table: appointments
-- ---------------------------------------------------------------------------
create table if not exists public.appointments (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null references public.profiles(id) on delete cascade,
  queue_session_id uuid not null references public.queue_sessions(id) on delete cascade,
  queue_number integer not null check (queue_number >= 1),
  appointment_date date not null,
  booking_timestamp timestamptz not null default now(),
  status text not null default 'waiting'
    check (status in ('waiting', 'consulting', 'completed', 'skipped', 'cancelled')),
  called_at timestamptz,
  completed_at timestamptz,
  skipped_at timestamptz,
  cancelled_at timestamptz,
  cancellation_reason text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (clinic_id, appointment_date, queue_number)
);

alter table public.queue_sessions
  add constraint fk_queue_sessions_current_appointment
  foreign key (current_appointment_id)
  references public.appointments(id)
  on delete set null;

-- Prevent duplicate active bookings by the same patient at the same clinic/day
create unique index if not exists idx_appointments_unique_active_booking
  on public.appointments (clinic_id, patient_id, appointment_date)
  where status in ('waiting', 'consulting', 'skipped');

-- Guarantee at most ONE patient in 'consulting' state per clinic per day
create unique index if not exists idx_appointments_single_consulting
  on public.appointments (clinic_id, appointment_date)
  where status = 'consulting';

create index if not exists idx_appointments_clinic_date_status_qnum
  on public.appointments (clinic_id, appointment_date, status, queue_number);

create index if not exists idx_appointments_patient_date
  on public.appointments (patient_id, appointment_date desc, booking_timestamp desc);

create trigger trg_appointments_updated_at
  before update on public.appointments
  for each row execute function public.handle_updated_at();

-- ---------------------------------------------------------------------------
-- Table: clinic_memberships (patients who joined a clinic's sanctuary)
-- ---------------------------------------------------------------------------
create table if not exists public.clinic_memberships (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  last_visited_at timestamptz not null default now(),
  unique (clinic_id, patient_id)
);

create index if not exists idx_clinic_memberships_patient
  on public.clinic_memberships (patient_id, last_visited_at desc);

create index if not exists idx_clinic_memberships_clinic
  on public.clinic_memberships (clinic_id);

-- ---------------------------------------------------------------------------
-- Table: queue_events (immutable audit trail for queue operations)
-- ---------------------------------------------------------------------------
create table if not exists public.queue_events (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  queue_session_id uuid not null references public.queue_sessions(id) on delete cascade,
  appointment_id uuid references public.appointments(id) on delete set null,
  actor_id uuid references auth.users(id) on delete set null,
  event_type text not null check (
    event_type in (
      'booked',
      'called',
      'completed',
      'skipped',
      'recalled',
      'cancelled',
      'paused',
      'resumed',
      'clinic_opened',
      'clinic_closed',
      'bookings_paused',
      'bookings_resumed'
    )
  ),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_queue_events_clinic_created
  on public.queue_events (clinic_id, created_at desc);
