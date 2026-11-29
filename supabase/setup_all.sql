-- ONE-STEP SETUP: paste this whole file into Supabase > SQL Editor and click Run.
-- It is 0001_init.sql, then seed.sql, then 0002_hardening.sql, then 0003_hifz.sql, then 0004_live.sql, then 0005_push.sql, then 0006_office.sql, then 0007_email_login.sql. The first office account uses the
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

-- Phone notifications that arrive even when the app is closed.
-- Needs 0001_init.sql and 0003_hifz.sql first.
--
-- How it works:
--   1. The app saves each phone's Firebase address in push_tokens.
--   2. When something happens (a notice, a message, marks, a new class...),
--      a trigger below writes one row to push_outbox saying who should hear
--      about it and what to say.
--   3. The database then pings the `push` Edge Function, which sends the
--      queued rows to Firebase and deletes them. Firebase wakes the phones.
--   4. Every 5 minutes a timer queues "class starts soon" reminders and pings
--      the function again, so nothing waits long if a ping was missed.
--
-- Nothing here can stop the original action: if queuing a notification fails,
-- the notice or message is still saved.

-- Background jobs: web requests from the database (pg_net) and a timer
-- (pg_cron). Both come with every Supabase project.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net;
  end if;
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

-- One row per phone. A phone that changes hands moves to the new person.
create table if not exists public.push_tokens (
  token      text primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  device     text not null default 'android',
  updated_at timestamptz not null default now()
);
create index if not exists push_tokens_user_idx on public.push_tokens (user_id);

-- Notifications waiting to be sent. Only the Edge Function reads this.
create table if not exists public.push_outbox (
  id         bigint generated always as identity primary key,
  user_ids   uuid[] not null,
  title      text not null,
  body       text not null default '',
  data       jsonb not null default '{}',
  created_at timestamptz not null default now()
);

-- Where the `push` Edge Function lives. Change the address if the app ever
-- moves to another Supabase project.
create table if not exists public.push_settings (
  id           boolean primary key default true check (id),
  function_url text not null
);
insert into public.push_settings (function_url)
values ('https://ftywzpjdhhmupkgcyrap.supabase.co/functions/v1/push')
on conflict (id) do nothing;

-- Classes that already got their "starts soon" reminder.
create table if not exists public.push_class_reminders (
  session_id uuid primary key references public.class_sessions (id) on delete cascade,
  sent_at    timestamptz not null default now()
);

-- None of these are readable from the app; it goes through the functions below.
alter table public.push_tokens          enable row level security;
alter table public.push_outbox          enable row level security;
alter table public.push_settings        enable row level security;
alter table public.push_class_reminders enable row level security;
revoke all on public.push_tokens, public.push_outbox, public.push_settings, public.push_class_reminders
  from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Called by the app
-- ---------------------------------------------------------------------------

create or replace function public.register_push_token(push_token text, device text default 'android')
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not exists (select 1 from profiles where id = auth.uid()) then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if push_token is null or length(push_token) not between 20 and 4096 then
    raise exception 'bad token';
  end if;
  insert into push_tokens (token, user_id, device, updated_at)
  values (push_token, auth.uid(), left(coalesce(device, 'android'), 20), now())
  on conflict (token) do update
    set user_id = excluded.user_id, device = excluded.device, updated_at = now();
  -- Keep the 10 most recent phones per person.
  delete from push_tokens
  where user_id = auth.uid()
    and token not in (
      select token from push_tokens where user_id = auth.uid() order by updated_at desc limit 10
    );
end $$;

create or replace function public.unregister_push_token(push_token text)
returns void language sql security definer set search_path = public as $$
  delete from public.push_tokens where token = push_token and user_id = auth.uid()
$$;

revoke execute on function public.register_push_token(text, text) from public, anon;
revoke execute on function public.unregister_push_token(text)     from public, anon;
grant  execute on function public.register_push_token(text, text) to authenticated;
grant  execute on function public.unregister_push_token(text)     to authenticated;

-- ---------------------------------------------------------------------------
-- Queuing and sending (server only)
-- ---------------------------------------------------------------------------

-- 2026 -> ২০২৬
create or replace function public.bn_digits(t text) returns text
language sql immutable as $$ select translate(t, '0123456789', '০১২৩৪৫৬৭৮৯') $$;

-- "৫/১২, ৭:৩০ PM" in Bangladesh time.
create or replace function public.bn_time(t timestamptz) returns text
language sql stable as $$
  select public.bn_digits(to_char(t at time zone 'Asia/Dhaka', 'FMDD/FMMM, FMHH12:MI AM'))
$$;

-- Everyone in a batch: its students and its teacher.
create or replace function public.push_batch_people(b uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(
    select student_id from batch_members where batch_id = b
    union
    select teacher_id from batches where id = b and teacher_id is not null
  )
$$;

create or replace function public.push_batch_students(b uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(select student_id from batch_members where batch_id = b)
$$;

create or replace function public.push_admins() returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(select id from profiles where role = 'admin')
$$;

-- Asks the Edge Function to send whatever is queued. The request leaves
-- after the current change is saved, so the function sees the new rows.
create or replace function public.push_ping() returns void
language plpgsql security definer set search_path = public as $$
declare
  url text;
begin
  select function_url into url from push_settings;
  if url is null or to_regnamespace('net') is null then return; end if;
  perform net.http_post(
    url := url,
    body := '{}'::jsonb,
    headers := '{"Content-Type": "application/json"}'::jsonb
  );
end $$;

-- Queues one notification for [recipients], leaving out whoever caused it
-- and people with no phone registered.
create or replace function public.push_enqueue(recipients uuid[], title text, body text, data jsonb default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare
  targets uuid[];
begin
  select array_agg(distinct u) into targets
  from unnest(recipients) u
  where u is not null
    and u is distinct from auth.uid()
    and exists (select 1 from push_tokens t where t.user_id = u);
  if targets is null then return; end if;
  insert into push_outbox (user_ids, title, body, data)
  values (targets, left(title, 120), left(coalesce(body, ''), 300), coalesce(data, '{}'));
  perform push_ping();
exception when others then
  raise warning 'push notification not queued: %', sqlerrm;
end $$;

-- The Edge Function takes up to [how_many] queued rows (and removes them).
create or replace function public.push_take(how_many int default 100)
returns setof public.push_outbox
language sql security definer set search_path = public as $$
  delete from push_outbox
  where id in (select id from push_outbox order by id limit how_many for update skip locked)
  returning *
$$;

revoke execute on function public.push_ping()                             from public, anon, authenticated;
revoke execute on function public.push_enqueue(uuid[], text, text, jsonb) from public, anon, authenticated;
revoke execute on function public.push_take(int)                          from public, anon, authenticated;
revoke execute on function public.push_batch_people(uuid)                 from public, anon, authenticated;
revoke execute on function public.push_batch_students(uuid)               from public, anon, authenticated;
revoke execute on function public.push_admins()                           from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.push_take(int) to service_role;
    grant select, delete on public.push_tokens to service_role;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- What triggers a notification, and what it says
-- ---------------------------------------------------------------------------

create or replace function public.push_on_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  who  text;
  what text;
  b    uuid;
  max_marks int;
begin
  case tg_table_name
  when 'announcements' then
    perform push_enqueue(
      case when new.batch_id is null then array(select id from profiles)
           else push_batch_people(new.batch_id) end,
      '📢 নতুন নোটিশ', new.title, jsonb_build_object('kind', 'notice', 'id', new.id));

  when 'messages' then
    select name into who from profiles where id = new.from_id;
    perform push_enqueue(array[new.to_id],
      '💬 ' || coalesce(who, 'নতুন বার্তা'), new.text, jsonb_build_object('kind', 'message', 'from', new.from_id));

  when 'homework' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '📝 নতুন হোমওয়ার্ক', new.title || ' · জমা: ' || bn_time(new.due_at),
      jsonb_build_object('kind', 'homework', 'id', new.id));

  when 'quizzes' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '❓ নতুন কুইজ', new.title, jsonb_build_object('kind', 'quiz', 'id', new.id));

  when 'class_sessions' then
    -- A weekly class is saved as one row per week: announce only the first.
    -- (The 15-minute reminder still comes for every week.)
    if not exists (
      select 1 from class_sessions c
      where c.batch_id = new.batch_id and c.title = new.title and c.id <> new.id
        and c.starts_at < new.starts_at
        and extract(epoch from new.starts_at - c.starts_at)::bigint % (7 * 86400) = 0
    ) then
      perform push_enqueue(push_batch_students(new.batch_id),
        '📅 নতুন ক্লাস', new.title || ' · ' || bn_time(new.starts_at),
        jsonb_build_object('kind', 'class', 'id', new.id));
    end if;

  when 'submissions' then
    select h.title, h.batch_id, h.max_marks into what, b, max_marks from homework h where h.id = new.homework_id;
    if tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(array(select teacher_id from batches where id = b),
        '📥 নতুন জমা', coalesce(who, '') || ' · ' || coalesce(what, ''),
        jsonb_build_object('kind', 'submission', 'id', new.id));
    elsif new.marks is not null and new.marks is distinct from old.marks then
      perform push_enqueue(array[new.student_id],
        '⭐ নম্বর দেওয়া হয়েছে',
        coalesce(what, 'হোমওয়ার্ক') || ': ' || bn_digits(new.marks || '/' || coalesce(max_marks, 10)),
        jsonb_build_object('kind', 'grade', 'id', new.id));
    end if;

  when 'fee_payments' then
    if tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(push_admins(),
        '💳 নতুন ফি জমা', coalesce(who, '') || ' · ৳' || bn_digits(new.amount::text) || ' · ' || new.month,
        jsonb_build_object('kind', 'payment', 'id', new.id));
    elsif new.status is distinct from old.status and new.status in ('confirmed', 'rejected') then
      perform push_enqueue(array[new.student_id],
        case when new.status = 'confirmed' then '✅ ফি গ্রহণ করা হয়েছে' else '⚠️ ফি গ্রহণ করা হয়নি' end,
        new.month || ' · ৳' || bn_digits(new.amount::text),
        jsonb_build_object('kind', 'payment', 'id', new.id));
    end if;

  when 'admission_requests' then
    perform push_enqueue(push_admins(),
      '🎓 নতুন ভর্তির আবেদন', new.name, jsonb_build_object('kind', 'admission', 'id', new.id));

  when 'hifz_records' then
    perform push_enqueue(array[new.student_id],
      '📖 হিফজ রেকর্ড',
      case new.kind when 'sabaq' then 'সবক' when 'sabqi' then 'সবকি' else 'মানযিল' end
        || ': সূরা ' || bn_digits(new.surah::text)
        || ', আয়াত ' || bn_digits(new.from_ayah || '–' || new.to_ayah),
      jsonb_build_object('kind', 'hifz', 'id', new.id));
  else
    null;
  end case;
  return null;
exception when others then
  raise warning 'push notification skipped: %', sqlerrm;
  return null;
end $$;

revoke execute on function public.push_on_change() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array[
    'announcements', 'messages', 'homework', 'quizzes', 'class_sessions',
    'fee_payments', 'admission_requests', 'hifz_records'
  ] loop
    execute format('drop trigger if exists push_notify on public.%I', t);
    execute format(
      'create trigger push_notify after insert on public.%I for each row execute function public.push_on_change()', t);
  end loop;
  drop trigger if exists push_notify on public.submissions;
  create trigger push_notify after insert or update of marks on public.submissions
    for each row execute function public.push_on_change();
  drop trigger if exists push_notify_status on public.fee_payments;
  create trigger push_notify_status after update of status on public.fee_payments
    for each row execute function public.push_on_change();
end $$;

-- ---------------------------------------------------------------------------
-- "Class starts soon" reminders, every 5 minutes
-- ---------------------------------------------------------------------------

-- Reminds the batch about classes starting in the next 15 minutes, once each.
create or replace function public.push_class_reminders() returns void
language plpgsql security definer set search_path = public as $$
declare
  due record;
  s   public.class_sessions;
  minutes int;
begin
  for due in
    insert into push_class_reminders (session_id)
    select id from class_sessions
    where starts_at > now() and starts_at <= now() + interval '15 minutes'
    on conflict do nothing
    returning session_id
  loop
    select * into s from class_sessions where id = due.session_id;
    minutes := greatest(1, ceil(extract(epoch from s.starts_at - now()) / 60)::int);
    perform push_enqueue(push_batch_people(s.batch_id),
      '⏰ ক্লাস শুরু হচ্ছে', s.title || ' · ' || bn_digits(minutes::text) || ' মিনিট পর',
      jsonb_build_object('kind', 'class', 'id', s.id));
  end loop;
  delete from push_class_reminders where sent_at < now() - interval '2 days';
  -- Catch anything a missed ping left behind.
  if exists (select 1 from push_outbox) then perform push_ping(); end if;
end $$;

revoke execute on function public.push_class_reminders() from public, anon, authenticated;

do $$
begin
  if to_regnamespace('cron') is not null then
    perform cron.schedule('push-class-reminders', '*/5 * * * *', 'select public.push_class_reminders()');
  end if;
end $$;

-- 0006: the office records fees paid in cash, and a quiz can be taken only once.
-- Safe to run more than once. Paste into Supabase > SQL Editor and click Run.

-- ---------------------------------------------------------------------------
-- Cash payments
-- ---------------------------------------------------------------------------

-- "cash" joins bKash, Nagad and Rocket.
alter table public.fee_payments drop constraint if exists fee_payments_method_check;
alter table public.fee_payments
  add constraint fee_payments_method_check check (method in ('bkash', 'nagad', 'rocket', 'cash'));

-- The office may write a payment for any student (a cash fee, already confirmed).
-- Students still only report their own, as pending (policy "student reports payment").
drop policy if exists "office records payment" on public.fee_payments;
create policy "office records payment" on public.fee_payments
  for insert with check (public.is_admin());

-- Phone notifications: a confirmed payment written by the office tells the
-- student it was received, instead of telling the office about a "new" payment.
-- Only the fee_payments part differs from 0005_push.sql.
create or replace function public.push_on_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  who  text;
  what text;
  b    uuid;
  max_marks int;
begin
  case tg_table_name
  when 'announcements' then
    perform push_enqueue(
      case when new.batch_id is null then array(select id from profiles)
           else push_batch_people(new.batch_id) end,
      '📢 নতুন নোটিশ', new.title, jsonb_build_object('kind', 'notice', 'id', new.id));

  when 'messages' then
    select name into who from profiles where id = new.from_id;
    perform push_enqueue(array[new.to_id],
      '💬 ' || coalesce(who, 'নতুন বার্তা'), new.text, jsonb_build_object('kind', 'message', 'from', new.from_id));

  when 'homework' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '📝 নতুন হোমওয়ার্ক', new.title || ' · জমা: ' || bn_time(new.due_at),
      jsonb_build_object('kind', 'homework', 'id', new.id));

  when 'quizzes' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '❓ নতুন কুইজ', new.title, jsonb_build_object('kind', 'quiz', 'id', new.id));

  when 'class_sessions' then
    -- A weekly class is saved as one row per week: announce only the first.
    -- (The 15-minute reminder still comes for every week.)
    if not exists (
      select 1 from class_sessions c
      where c.batch_id = new.batch_id and c.title = new.title and c.id <> new.id
        and c.starts_at < new.starts_at
        and extract(epoch from new.starts_at - c.starts_at)::bigint % (7 * 86400) = 0
    ) then
      perform push_enqueue(push_batch_students(new.batch_id),
        '📅 নতুন ক্লাস', new.title || ' · ' || bn_time(new.starts_at),
        jsonb_build_object('kind', 'class', 'id', new.id));
    end if;

  when 'submissions' then
    select h.title, h.batch_id, h.max_marks into what, b, max_marks from homework h where h.id = new.homework_id;
    if tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(array(select teacher_id from batches where id = b),
        '📥 নতুন জমা', coalesce(who, '') || ' · ' || coalesce(what, ''),
        jsonb_build_object('kind', 'submission', 'id', new.id));
    elsif new.marks is not null and new.marks is distinct from old.marks then
      perform push_enqueue(array[new.student_id],
        '⭐ নম্বর দেওয়া হয়েছে',
        coalesce(what, 'হোমওয়ার্ক') || ': ' || bn_digits(new.marks || '/' || coalesce(max_marks, 10)),
        jsonb_build_object('kind', 'grade', 'id', new.id));
    end if;

  when 'fee_payments' then
    if tg_op = 'INSERT' and new.status = 'confirmed' then
      -- The office took the fee in cash: tell the student it was received.
      perform push_enqueue(array[new.student_id],
        '✅ ফি গ্রহণ করা হয়েছে',
        new.month || ' · ৳' || bn_digits(new.amount::text),
        jsonb_build_object('kind', 'payment', 'id', new.id));
    elsif tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(push_admins(),
        '💳 নতুন ফি জমা', coalesce(who, '') || ' · ৳' || bn_digits(new.amount::text) || ' · ' || new.month,
        jsonb_build_object('kind', 'payment', 'id', new.id));
    elsif new.status is distinct from old.status and new.status in ('confirmed', 'rejected') then
      perform push_enqueue(array[new.student_id],
        case when new.status = 'confirmed' then '✅ ফি গ্রহণ করা হয়েছে' else '⚠️ ফি গ্রহণ করা হয়নি' end,
        new.month || ' · ৳' || bn_digits(new.amount::text),
        jsonb_build_object('kind', 'payment', 'id', new.id));
    end if;

  when 'admission_requests' then
    perform push_enqueue(push_admins(),
      '🎓 নতুন ভর্তির আবেদন', new.name, jsonb_build_object('kind', 'admission', 'id', new.id));

  when 'hifz_records' then
    perform push_enqueue(array[new.student_id],
      '📖 হিফজ রেকর্ড',
      case new.kind when 'sabaq' then 'সবক' when 'sabqi' then 'সবকি' else 'মানযিল' end
        || ': সূরা ' || bn_digits(new.surah::text)
        || ', আয়াত ' || bn_digits(new.from_ayah || '–' || new.to_ayah),
      jsonb_build_object('kind', 'hifz', 'id', new.id));
  else
    null;
  end case;
  return null;
exception when others then
  raise warning 'push notification skipped: %', sqlerrm;
  return null;
end $$;

revoke execute on function public.push_on_change() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- One attempt per quiz
-- ---------------------------------------------------------------------------

-- Same as 0001_init.sql, but a second attempt is refused instead of replacing
-- the first score.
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
  if exists (select 1 from public.quiz_attempts where quiz_id = target_quiz and student_id = auth.uid()) then
    raise exception 'quiz already taken';
  end if;
  select correct_indexes into correct from public.quiz_answers where quiz_id = target_quiz;
  total := coalesce(array_length(correct, 1), 0);
  for i in 1..total loop
    if answers[i] = correct[i] then score := score + 1; end if;
  end loop;
  insert into public.quiz_attempts (quiz_id, student_id, score, total)
  values (target_quiz, auth.uid(), score, total);
  return score;
end $$;

revoke execute on function public.submit_quiz(uuid, int[]) from public, anon;
grant  execute on function public.submit_quiz(uuid, int[]) to authenticated;

-- Sign in with an email code or a Google account, as well as a phone number.
-- Run after 0006_office.sql. Safe to run more than once.
--
-- The office can now give each person an email address as well as a phone
-- number. Whoever signs in with that email (a code sent by email, or Google)
-- gets that person's account, exactly as signing in with the phone number does.
--
-- Emails are stored in lower case, so Ali@Gmail.com and ali@gmail.com match.

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

alter table public.allowed_people     add column if not exists email text;
alter table public.profiles           add column if not exists email text;
alter table public.admission_requests add column if not exists email text;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'allowed_people_email_key') then
    alter table public.allowed_people add constraint allowed_people_email_key unique (email);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'allowed_people_email_lower') then
    alter table public.allowed_people add constraint allowed_people_email_lower
      check (email is null or (email = lower(btrim(email)) and email like '_%@_%'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_email_key') then
    alter table public.profiles add constraint profiles_email_key unique (email);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'admission_requests_email_lower') then
    alter table public.admission_requests add constraint admission_requests_email_lower
      check (email is null or (email = lower(btrim(email)) and email like '_%@_%'));
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- New sign-ins: create the profile from allowed_people
-- ---------------------------------------------------------------------------
--
-- Runs when a sign-in is confirmed (the code was right, or Google said yes),
-- not when a code is merely asked for, so typing someone else's email or
-- number never claims their account.

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  p public.allowed_people;
  matched boolean := false;
begin
  -- Already has an account.
  if exists (select 1 from public.profiles where id = new.id) then
    return new;
  end if;

  if coalesce(new.phone, '') <> '' and new.phone_confirmed_at is not null then
    select * into p from public.allowed_people where phone = new.phone;
    matched := found;
  end if;
  if not matched and coalesce(new.email, '') <> '' and new.email_confirmed_at is not null then
    select * into p from public.allowed_people where email = lower(btrim(new.email));
    matched := found;
  end if;
  if not matched then
    return new;
  end if;

  -- This person already signed in another way (for example by phone before
  -- email sign-in existed). Their account stays with that sign-in; the app
  -- tells them to use it.
  if exists (select 1 from public.profiles
             where phone = p.phone or (p.email is not null and email = p.email)) then
    return new;
  end if;

  insert into public.profiles (id, name, phone, email, role)
  values (new.id, p.name, p.phone, p.email, p.role)
  on conflict do nothing;
  if found and p.role = 'student' and p.batch_id is not null then
    insert into public.batch_members (batch_id, student_id)
    values (p.batch_id, new.id)
    on conflict do nothing;
  end if;
  return new;
end $$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

drop trigger if exists on_auth_user_confirmed on auth.users;
create trigger on_auth_user_confirmed
  after update of phone_confirmed_at, email_confirmed_at on auth.users
  for each row execute function public.handle_new_user();

-- Tells the signed-in person why they have no account yet: 'taken' when the
-- office's entry for their email or number was already used by another
-- sign-in, otherwise 'unknown'. Says nothing about anyone else.
create or replace function public.my_sign_in_problem() returns text
language plpgsql stable security definer set search_path = public as $$
declare
  u record;
  p public.allowed_people;
begin
  select phone, email into u from auth.users where id = auth.uid();
  if not found then return 'unknown'; end if;
  select * into p from public.allowed_people
   where (coalesce(u.phone, '') <> '' and phone = u.phone)
      or (coalesce(u.email, '') <> '' and email = lower(btrim(u.email)))
   limit 1;
  if found and exists (select 1 from public.profiles where id <> auth.uid()
                       and (phone = p.phone or (p.email is not null and email = p.email))) then
    return 'taken';
  end if;
  return 'unknown';
end $$;

revoke execute on function public.my_sign_in_problem() from public, anon;
grant execute on function public.my_sign_in_problem() to authenticated;

-- ---------------------------------------------------------------------------
-- Approving an admission also passes on the email
-- ---------------------------------------------------------------------------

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

  insert into public.allowed_people (phone, name, role, batch_id, email)
  values (r.phone, r.name, 'student', target_batch, r.email)
  on conflict (phone) do update
    set batch_id = excluded.batch_id,
        email = coalesce(public.allowed_people.email, excluded.email);

  -- If they already have an account (e.g. joining a second course), add them now.
  select id into existing from public.profiles where phone = r.phone;
  if existing is not null then
    insert into public.batch_members (batch_id, student_id)
    values (target_batch, existing) on conflict do nothing;
  end if;
end $$;
