-- ONE-STEP SETUP: paste this whole file into Supabase > SQL Editor and click Run.
-- It is 0001_init.sql, then seed.sql, then 0002_hardening.sql, then 0003_hifz.sql, then 0004_live.sql. The first office account uses the
-- principal's number from the website (01758-112060); change it below if needed.

-- As-Suffah Online Madrasa: database tables and access rules.
-- Run this once in the Supabase dashboard (SQL Editor), or with `supabase db push`.
--
-- Phone numbers are stored the way Supabase Auth stores them: country code,
-- no plus sign, e.g. 8801700000001.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- People
-- ---------------------------------------------------------------------------

-- Who may sign in. The office adds teachers here, and approving an admission
-- adds the student here. When that phone number first signs in, a profile is
-- created automatically from this row.
create table public.allowed_people (
  phone      text primary key,
  name       text not null,
  role       text not null check (role in ('student', 'teacher', 'admin')),
  batch_id   uuid,                         -- first batch for a new student
  created_at timestamptz not null default now()
);

create table public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  name       text not null,
  phone      text not null unique,
  role       text not null check (role in ('student', 'teacher', 'admin')),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Courses
-- ---------------------------------------------------------------------------

create table public.courses (
  id            text primary key,
  title         text not null,
  description   text not null default '',
  admission_fee int,
  monthly_fee   int,
  sort          int not null default 0
);

create table public.semesters (
  id        uuid primary key default gen_random_uuid(),
  course_id text not null references public.courses (id) on delete cascade,
  title     text not null,
  sort      int not null default 0
);

create table public.lessons (
  id            uuid primary key default gen_random_uuid(),
  semester_id   uuid not null references public.semesters (id) on delete cascade,
  title         text not null,
  recording_key text,   -- file name in Cloudflare R2
  notes_key     text,   -- file name in Cloudflare R2
  sort          int not null default 0
);

create table public.batches (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  course_id  text not null references public.courses (id),
  gender     text not null check (gender in ('brothers', 'sisters')),
  teacher_id uuid references public.profiles (id)
);

alter table public.allowed_people
  add constraint allowed_people_batch_fk foreign key (batch_id) references public.batches (id);

create table public.batch_members (
  batch_id   uuid not null references public.batches (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  primary key (batch_id, student_id)
);

-- ---------------------------------------------------------------------------
-- Classes, homework, quizzes
-- ---------------------------------------------------------------------------

create table public.class_sessions (
  id               uuid primary key default gen_random_uuid(),
  batch_id         uuid not null references public.batches (id) on delete cascade,
  title            text not null,
  starts_at        timestamptz not null,
  duration_minutes int not null default 60,
  meeting_url      text not null default ''
);

create table public.attendance (
  session_id uuid not null references public.class_sessions (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  present    boolean not null default true,
  primary key (session_id, student_id)
);

create table public.homework (
  id           uuid primary key default gen_random_uuid(),
  batch_id     uuid not null references public.batches (id) on delete cascade,
  title        text not null,
  instructions text not null default '',
  kind         text not null check (kind in ('recitation', 'written')),
  due_at       timestamptz not null,
  max_marks    int not null default 10
);

create table public.submissions (
  id           uuid primary key default gen_random_uuid(),
  homework_id  uuid not null references public.homework (id) on delete cascade,
  student_id   uuid not null references public.profiles (id) on delete cascade,
  submitted_at timestamptz not null default now(),
  content      text not null,  -- written answer, or R2 file name of the recording
  marks        int,
  feedback     text,
  unique (homework_id, student_id)
);

-- Questions are visible to students; the correct answers are kept in a
-- separate table that students cannot read. Grading happens in submit_quiz().
create table public.quizzes (
  id        uuid primary key default gen_random_uuid(),
  batch_id  uuid not null references public.batches (id) on delete cascade,
  title     text not null,
  questions jsonb not null  -- [{"question": "...", "options": ["...", "..."]}]
);

create table public.quiz_answers (
  quiz_id         uuid primary key references public.quizzes (id) on delete cascade,
  correct_indexes int[] not null
);

create table public.quiz_attempts (
  quiz_id    uuid not null references public.quizzes (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  score      int not null,
  total      int not null,
  taken_at   timestamptz not null default now(),
  primary key (quiz_id, student_id)
);

-- ---------------------------------------------------------------------------
-- Notices, messages, fees, admissions
-- ---------------------------------------------------------------------------

create table public.announcements (
  id        uuid primary key default gen_random_uuid(),
  batch_id  uuid references public.batches (id) on delete cascade,  -- null = everyone
  title     text not null,
  body      text not null default '',
  author_id uuid not null references public.profiles (id),
  posted_at timestamptz not null default now()
);

create table public.messages (
  id      uuid primary key default gen_random_uuid(),
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id   uuid not null references public.profiles (id) on delete cascade,
  text    text not null,
  sent_at timestamptz not null default now()
);

create table public.fee_payments (
  id             uuid primary key default gen_random_uuid(),
  student_id     uuid not null references public.profiles (id) on delete cascade,
  month          text not null,
  amount         int not null check (amount > 0),
  method         text not null check (method in ('bkash', 'nagad', 'rocket')),
  transaction_id text not null unique,
  status         text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  created_at     timestamptz not null default now()
);

create table public.admission_requests (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  phone        text not null,
  course_id    text not null references public.courses (id),
  gender       text not null check (gender in ('brothers', 'sisters')),
  requested_at timestamptz not null default now(),
  status       text not null default 'pending' check (status in ('pending', 'approved', 'rejected'))
);

-- ---------------------------------------------------------------------------
-- Helper functions used by the access rules
-- ---------------------------------------------------------------------------

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() = 'admin', false)
$$;

create or replace function public.teaches(b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.batches where id = b and teacher_id = auth.uid())
$$;

create or replace function public.studies_in(b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.batch_members where batch_id = b and student_id = auth.uid())
$$;

create or replace function public.can_see_batch(b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin() or public.teaches(b) or public.studies_in(b)
$$;

-- Is [other] someone the current user shares a batch with (or staff)?
create or replace function public.can_message(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.profiles where id = other and role = 'admin')
      or exists (
        select 1 from public.batches b
        left join public.batch_members m on m.batch_id = b.id
        where (b.teacher_id = auth.uid() and m.student_id = other)
           or (b.teacher_id = other and m.student_id = auth.uid())
      )
$$;

-- ---------------------------------------------------------------------------
-- New sign-ins: create the profile from allowed_people
-- ---------------------------------------------------------------------------

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  p public.allowed_people;
begin
  select * into p from public.allowed_people where phone = new.phone;
  if found then
    insert into public.profiles (id, name, phone, role)
    values (new.id, p.name, p.phone, p.role)
    on conflict (id) do nothing;
    if p.role = 'student' and p.batch_id is not null then
      insert into public.batch_members (batch_id, student_id)
      values (p.batch_id, new.id)
      on conflict do nothing;
    end if;
  end if;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------

-- Office approves an admission and chooses the batch.
create or replace function public.approve_admission(request_id uuid, target_batch uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  r public.admission_requests;
  existing uuid;
begin
  if not public.is_admin() then raise exception 'only the office can approve admissions'; end if;
  select * into r from public.admission_requests where id = request_id for update;
  if not found then raise exception 'admission request not found'; end if;

  update public.admission_requests set status = 'approved' where id = request_id;

  insert into public.allowed_people (phone, name, role, batch_id)
  values (r.phone, r.name, 'student', target_batch)
  on conflict (phone) do update set batch_id = excluded.batch_id;

  -- If they already have an account (e.g. joining a second course), add them now.
  select id into existing from public.profiles where phone = r.phone;
  if existing is not null then
    insert into public.batch_members (batch_id, student_id)
    values (target_batch, existing) on conflict do nothing;
  end if;
end $$;

-- Student submits a quiz; marked on the server so answers stay hidden.
create or replace function public.submit_quiz(target_quiz uuid, answers int[]) returns int
language plpgsql security definer set search_path = public as $$
declare
  q public.quizzes;
  correct int[];
  score int := 0;
  total int;
begin
  select * into q from public.quizzes where id = target_quiz;
  if not found or not public.studies_in(q.batch_id) then raise exception 'not allowed'; end if;
  select correct_indexes into correct from public.quiz_answers where quiz_id = target_quiz;
  total := coalesce(array_length(correct, 1), 0);
  for i in 1..total loop
    if answers[i] = correct[i] then score := score + 1; end if;
  end loop;
  insert into public.quiz_attempts (quiz_id, student_id, score, total)
  values (target_quiz, auth.uid(), score, total)
  on conflict (quiz_id, student_id) do update set score = excluded.score, total = excluded.total, taken_at = now();
  return score;
end $$;

-- ---------------------------------------------------------------------------
-- Access rules (row level security)
-- ---------------------------------------------------------------------------

alter table public.allowed_people     enable row level security;
alter table public.profiles           enable row level security;
alter table public.courses            enable row level security;
alter table public.semesters          enable row level security;
alter table public.lessons            enable row level security;
alter table public.batches            enable row level security;
alter table public.batch_members      enable row level security;
alter table public.class_sessions     enable row level security;
alter table public.attendance         enable row level security;
alter table public.homework           enable row level security;
alter table public.submissions        enable row level security;
alter table public.quizzes            enable row level security;
alter table public.quiz_answers       enable row level security;
alter table public.quiz_attempts      enable row level security;
alter table public.announcements      enable row level security;
alter table public.messages           enable row level security;
alter table public.fee_payments       enable row level security;
alter table public.admission_requests enable row level security;

-- allowed_people: office only
create policy "office manages allowed people" on public.allowed_people
  for all using (public.is_admin()) with check (public.is_admin());

-- profiles: you see yourself, the people in your batches (teacher <-> students)
-- and the office; the office sees everyone. Students do not see each other's numbers.
create policy "see related profiles" on public.profiles
  for select using (id = auth.uid() or public.can_message(id));
create policy "office edits profiles" on public.profiles
  for all using (public.is_admin()) with check (public.is_admin());

-- course catalogue: public (shown on the admission form)
create policy "anyone reads courses"   on public.courses   for select using (true);
create policy "anyone reads semesters" on public.semesters for select using (true);
create policy "office edits courses"   on public.courses   for all using (public.is_admin()) with check (public.is_admin());
create policy "office edits semesters" on public.semesters for all using (public.is_admin()) with check (public.is_admin());

-- lessons: signed-in users read; teachers of that course and office edit
create policy "signed-in users read lessons" on public.lessons
  for select using (auth.uid() is not null);
create policy "staff edit lessons" on public.lessons
  for all using (public.my_role() in ('teacher', 'admin'))
  with check (public.my_role() in ('teacher', 'admin'));

-- batches and members
create policy "see own batches" on public.batches
  for select using (public.can_see_batch(id));
create policy "office edits batches" on public.batches
  for all using (public.is_admin()) with check (public.is_admin());
create policy "see members of own batches" on public.batch_members
  for select using (public.can_see_batch(batch_id));
create policy "office edits members" on public.batch_members
  for all using (public.is_admin()) with check (public.is_admin());

-- class sessions
create policy "see classes of own batches" on public.class_sessions
  for select using (public.can_see_batch(batch_id));
create policy "teacher edits own classes" on public.class_sessions
  for all using (public.is_admin() or public.teaches(batch_id))
  with check (public.is_admin() or public.teaches(batch_id));

-- attendance
create policy "see attendance" on public.attendance
  for select using (
    student_id = auth.uid() or public.is_admin()
    or exists (select 1 from public.class_sessions s where s.id = session_id and public.teaches(s.batch_id))
  );
create policy "teacher takes attendance" on public.attendance
  for all using (
    public.is_admin()
    or exists (select 1 from public.class_sessions s where s.id = session_id and public.teaches(s.batch_id))
  ) with check (
    public.is_admin()
    or exists (select 1 from public.class_sessions s where s.id = session_id and public.teaches(s.batch_id))
  );

-- homework
create policy "see homework of own batches" on public.homework
  for select using (public.can_see_batch(batch_id));
create policy "teacher sets homework" on public.homework
  for all using (public.is_admin() or public.teaches(batch_id))
  with check (public.is_admin() or public.teaches(batch_id));

-- submissions: student sees/sends own (but cannot give themselves marks); teacher sees and marks
create policy "see submissions" on public.submissions
  for select using (
    student_id = auth.uid() or public.is_admin()
    or exists (select 1 from public.homework h where h.id = homework_id and public.teaches(h.batch_id))
  );
create policy "student submits" on public.submissions
  for insert with check (
    student_id = auth.uid() and marks is null and feedback is null
    and exists (select 1 from public.homework h where h.id = homework_id and public.studies_in(h.batch_id))
  );
create policy "student resubmits before marking" on public.submissions
  for update using (student_id = auth.uid() and marks is null)
  with check (student_id = auth.uid() and marks is null and feedback is null);
create policy "teacher marks" on public.submissions
  for update using (
    public.is_admin()
    or exists (select 1 from public.homework h where h.id = homework_id and public.teaches(h.batch_id))
  );

-- quizzes
create policy "see quizzes of own batches" on public.quizzes
  for select using (public.can_see_batch(batch_id));
create policy "teacher edits quizzes" on public.quizzes
  for all using (public.is_admin() or public.teaches(batch_id))
  with check (public.is_admin() or public.teaches(batch_id));
create policy "only staff see answers" on public.quiz_answers
  for all using (
    public.is_admin()
    or exists (select 1 from public.quizzes q where q.id = quiz_id and public.teaches(q.batch_id))
  ) with check (
    public.is_admin()
    or exists (select 1 from public.quizzes q where q.id = quiz_id and public.teaches(q.batch_id))
  );
create policy "see quiz results" on public.quiz_attempts
  for select using (
    student_id = auth.uid() or public.is_admin()
    or exists (select 1 from public.quizzes q where q.id = quiz_id and public.teaches(q.batch_id))
  );
-- (students write attempts only through submit_quiz)

-- announcements
create policy "see notices" on public.announcements
  for select using (auth.uid() is not null and (batch_id is null or public.can_see_batch(batch_id)));
create policy "staff post notices" on public.announcements
  for insert with check (
    author_id = auth.uid()
    and (public.is_admin() or (batch_id is not null and public.teaches(batch_id)))
  );

-- messages
create policy "see own messages" on public.messages
  for select using (from_id = auth.uid() or to_id = auth.uid());
create policy "send messages" on public.messages
  for insert with check (from_id = auth.uid() and public.can_message(to_id));

-- fees
create policy "see own fees" on public.fee_payments
  for select using (student_id = auth.uid() or public.is_admin());
create policy "student reports payment" on public.fee_payments
  for insert with check (student_id = auth.uid() and status = 'pending');
create policy "office confirms payment" on public.fee_payments
  for update using (public.is_admin()) with check (public.is_admin());

-- admissions: anyone (even not signed in) can apply; office reviews
create policy "anyone applies" on public.admission_requests
  for insert with check (status = 'pending');
create policy "office sees admissions" on public.admission_requests
  for select using (public.is_admin());
create policy "office updates admissions" on public.admission_requests
  for update using (public.is_admin()) with check (public.is_admin());

-- Live updates for chat and notices
alter publication supabase_realtime add table public.messages, public.announcements;

-- Starting data: the two courses from the website, and the first office account.
-- Run after 0001_init.sql. Edit the phone number on the last lines first.

insert into public.courses (id, title, description, admission_fee, monthly_fee, sort) values
  ('quran', 'কুরআন শিক্ষা কোর্স',
   'নূরানী পদ্ধতিতে আরবি হরফ থেকে শুরু করে সহীহ তিলাওয়াত। প্রায় ৪ মাস।', null, null, 1),
  ('alema', 'বিশেষ আলেমা কোর্স',
   '৪ বছরের কোর্স, প্রতি বছর ৬ মাসের দুটি সেমিস্টার। আরবি ভাষা, নাহু-সরফ, ফিকহ ও তাফসীর।', 1000, 500, 2)
on conflict (id) do nothing;

with s as (
  insert into public.semesters (course_id, title, sort) values
    ('quran', 'ধাপ ১: হরফ ও হরকত', 1),
    ('quran', 'ধাপ ২: নূরানী ও প্রাথমিক তাজবীদ', 2),
    ('quran', 'ধাপ ৩: আমপারা ও কুরআন অনুশীলন', 3),
    ('quran', 'ধাপ ৪: সাবলীল তিলাওয়াত', 4),
    ('alema', 'দ্বীনি ফাউন্ডেশন (৪ মাস)', 1),
    ('alema', '১ম বছর: ভিত্তি স্থাপন', 2),
    ('alema', '২য় বছর: প্রয়োগ ও বিধান', 3),
    ('alema', '৩য় বছর: সাহিত্য ও অনুধাবন', 4),
    ('alema', '৪র্থ বছর: পূর্ণতা ও আত্মিক উন্নয়ন', 5)
  returning id, course_id, sort
)
insert into public.lessons (semester_id, title, sort)
select s.id, l.title, l.sort
from s
join (values
  ('quran', 1, 'আরবি হরফ পরিচিতি', 1), ('quran', 1, 'হরকত: যবর, যের, পেশ', 2),
  ('quran', 2, 'মাখরাজ', 1), ('quran', 2, 'মদ ও গুন্নাহ', 2),
  ('quran', 3, 'আমপারা', 1),
  ('quran', 4, 'গুরুত্বপূর্ণ সূরা মুখস্থ ও দোয়া', 1),
  ('alema', 1, 'কায়েদা', 1), ('alema', 1, 'সূরা ফাতিহা ও সূরা ফীল থেকে সূরা নাস (অর্থসহ)', 2),
  ('alema', 1, 'মাসনূন দোয়া (অর্থসহ)', 3), ('alema', 1, 'নামাজের মাসায়েল', 4),
  ('alema', 2, 'আরবি শিক্ষা ১ম ও ২য় খণ্ড', 1), ('alema', 2, 'মিযান', 2),
  ('alema', 2, 'মুনশাইব', 3), ('alema', 2, 'সাফওয়াতুল মাসাদির', 4),
  ('alema', 3, 'নাহবেমীর', 1), ('alema', 3, 'শরহু মিয়াতি আমিল', 2), ('alema', 3, 'ইলমুস সরফ', 3),
  ('alema', 4, 'হেদায়াতুন নাহু', 1), ('alema', 4, 'আল-কিরাআতুর রাশিদাহ', 2),
  ('alema', 4, 'নির্বাচিত কুরআন তরজমা', 3), ('alema', 4, 'নূরুল ইযাহ', 4),
  ('alema', 5, 'নির্বাচিত কুরআন তরজমা', 1), ('alema', 5, 'সংক্ষিপ্ত তাফসীর', 2), ('alema', 5, 'কাসাসুন নাবিয়্যিন', 3)
) as l(course_id, semester_sort, title, sort)
  on l.course_id = s.course_id and l.semester_sort = s.sort;

-- The first office (admin) account. Replace the number with the principal's
-- phone: country code, no plus sign, no spaces (e.g. 8801758112060).
insert into public.allowed_people (phone, name, role)
values ('8801758112060', 'প্রিন্সিপাল', 'admin')
on conflict (phone) do nothing;

-- Tightening after Supabase's security and performance checks.

-- The sign-up trigger is never meant to be called directly.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Approving admissions and submitting quizzes need a signed-in user.
-- (Both functions also check the person's role themselves.)
revoke execute on function public.approve_admission(uuid, uuid) from public, anon;
revoke execute on function public.submit_quiz(uuid, int[]) from public, anon;
grant  execute on function public.approve_admission(uuid, uuid) to authenticated;
grant  execute on function public.submit_quiz(uuid, int[]) to authenticated;

-- The small helpers (my_role, is_admin, teaches, studies_in, can_see_batch,
-- can_message) stay callable: the access rules run them as the visitor, and they
-- only answer questions about the visitor themselves.

-- Indexes for the links between tables, so lookups stay fast as data grows.
create index if not exists admission_requests_course_idx on public.admission_requests (course_id);
create index if not exists allowed_people_batch_idx     on public.allowed_people (batch_id);
create index if not exists announcements_author_idx     on public.announcements (author_id);
create index if not exists announcements_batch_idx      on public.announcements (batch_id);
create index if not exists attendance_student_idx       on public.attendance (student_id);
create index if not exists batch_members_student_idx    on public.batch_members (student_id);
create index if not exists batches_course_idx           on public.batches (course_id);
create index if not exists batches_teacher_idx          on public.batches (teacher_id);
create index if not exists class_sessions_batch_idx     on public.class_sessions (batch_id);
create index if not exists fee_payments_student_idx     on public.fee_payments (student_id);
create index if not exists homework_batch_idx           on public.homework (batch_id);
create index if not exists lessons_semester_idx         on public.lessons (semester_id);
create index if not exists messages_from_idx            on public.messages (from_id);
create index if not exists messages_to_idx              on public.messages (to_id);
create index if not exists quiz_attempts_student_idx    on public.quiz_attempts (student_id);
create index if not exists quizzes_batch_idx            on public.quizzes (batch_id);
create index if not exists semesters_course_idx         on public.semesters (course_id);
create index if not exists submissions_student_idx      on public.submissions (student_id);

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

-- Live updates and the weekly hifz leaderboard. Needs 0003_hifz.sql first.

-- Send row changes to the app as they happen (Supabase Realtime). Each person
-- still only receives the rows the access rules let them read.
do $$
declare t text;
begin
  foreach t in array array[
    'messages', 'announcements', 'homework', 'submissions', 'quizzes', 'quiz_attempts',
    'class_sessions', 'attendance', 'fee_payments', 'admission_requests', 'hifz_records',
    'batch_members', 'lessons'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Students can't read each other's hifz records, so the leaderboard for a
-- batch is worked out here: new ayahs accepted in the last 7 days, and in all.
create or replace function public.hifz_leaderboard(target_batch uuid)
returns table (student_id uuid, name text, week_ayahs int, total_ayahs int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.can_see_batch(target_batch) then
    raise exception 'not your batch' using errcode = '42501';
  end if;
  return query
    select p.id, p.name,
      (select count(distinct (r.surah, a))::int
         from hifz_records r, generate_series(r.from_ayah, r.to_ayah) a
        where r.student_id = p.id and r.kind = 'sabaq' and r.grade <> 'repeat'
          and r.recorded_on > current_date - 7),
      (select count(distinct (r.surah, a))::int
         from hifz_records r, generate_series(r.from_ayah, r.to_ayah) a
        where r.student_id = p.id and r.kind = 'sabaq' and r.grade <> 'repeat')
    from batch_members m
    join profiles p on p.id = m.student_id
    where m.batch_id = target_batch;
end $$;

revoke execute on function public.hifz_leaderboard(uuid) from public, anon;
grant  execute on function public.hifz_leaderboard(uuid) to authenticated;
