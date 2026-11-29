-- Quran hifz (memorisation) progress.
--
-- Each row is one recitation a teacher heard from a student on a day:
--   sabaq  = the new portion memorised today
--   sabqi  = revision of recent portions
--   manzil = revision of older portions
-- Progress (how much of the Quran a student has memorised) is worked out in
-- the app from the sabaq rows that were not marked "repeat".

create table if not exists public.hifz_records (
  id          uuid primary key default gen_random_uuid(),
  student_id  uuid not null references public.profiles (id) on delete cascade,
  recorded_by uuid references public.profiles (id) on delete set null default auth.uid(),
  recorded_on date not null default current_date,
  kind        text not null check (kind in ('sabaq', 'sabqi', 'manzil')),
  surah       int  not null check (surah between 1 and 114),
  from_ayah   int  not null check (from_ayah >= 1),
  to_ayah     int  not null check (to_ayah >= from_ayah),
  grade       text not null check (grade in ('excellent', 'good', 'fair', 'repeat')),
  mistakes    int  not null default 0 check (mistakes >= 0),
  note        text not null default '',
  created_at  timestamptz not null default now()
);

create index if not exists hifz_records_student_idx  on public.hifz_records (student_id, recorded_on);
create index if not exists hifz_records_recorder_idx on public.hifz_records (recorded_by);

-- Does the current user teach a batch that [student] is in?
create or replace function public.teaches_student(student uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.batch_members m
    join public.batches b on b.id = m.batch_id
    where m.student_id = student and b.teacher_id = auth.uid()
  )
$$;

alter table public.hifz_records enable row level security;

drop policy if exists "see hifz records" on public.hifz_records;
create policy "see hifz records" on public.hifz_records
  for select using (
    student_id = (select auth.uid()) or public.is_admin() or public.teaches_student(student_id)
  );

drop policy if exists "teacher records hifz" on public.hifz_records;
create policy "teacher records hifz" on public.hifz_records
  for all using (public.is_admin() or public.teaches_student(student_id))
  with check (public.is_admin() or public.teaches_student(student_id));
