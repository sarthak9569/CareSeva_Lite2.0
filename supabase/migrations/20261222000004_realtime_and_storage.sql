-- CareSeva Lite — Migration 004: Realtime Publication & Storage Buckets

-- ---------------------------------------------------------------------------
-- Enable Supabase Realtime for queue_sessions and appointments
-- (RLS filters every broadcasted row: patients receive only aggregate
--  queue_sessions for clinics they joined, and only their own appointments.)
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'queue_sessions'
    ) then
      alter publication supabase_realtime add table public.queue_sessions;
    end if;

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'appointments'
    ) then
      alter publication supabase_realtime add table public.appointments;
    end if;
  end if;
end;
$$;

-- Use full replica identity on queue_sessions so UPDATE payloads always include clinic_id
alter table public.queue_sessions replica identity full;
alter table public.appointments replica identity full;

-- ---------------------------------------------------------------------------
-- Storage bucket: doctor-avatars (public read, owner-scoped write)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'doctor-avatars',
  'doctor-avatars',
  true,
  2097152, -- 2 MiB
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "doctor_avatars_public_read" on storage.objects;
create policy "doctor_avatars_public_read"
  on storage.objects for select
  using (bucket_id = 'doctor-avatars');

drop policy if exists "doctor_avatars_owner_upload" on storage.objects;
create policy "doctor_avatars_owner_upload"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'doctor-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "doctor_avatars_owner_update" on storage.objects;
create policy "doctor_avatars_owner_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'doctor-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "doctor_avatars_owner_delete" on storage.objects;
create policy "doctor_avatars_owner_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'doctor-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
