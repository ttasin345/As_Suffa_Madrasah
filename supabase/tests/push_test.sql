-- Checks that the right people get phone notifications (0005_push.sql).
-- See supabase/tests/README.md for how to run it. Uses a stand-in for pg_net
-- that just counts the pings.
\set ON_ERROR_STOP 1
grant usage on schema public to anon, authenticated;
grant all on public.quizzes, public.admission_requests, public.announcements, public.messages, public.homework,
  public.submissions, public.fee_payments, public.class_sessions, public.hifz_records to anon, authenticated;

update allowed_people set phone = '8801900000001' where role = 'admin';
insert into allowed_people (phone, name, role) values
  ('8801800000001', 'Teacher', 'teacher'),
  ('8801700000001', 'Student', 'student'),
  ('8801700000002', 'Other', 'student');
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-00000000000a', '8801900000001'),
  ('00000000-0000-0000-0000-00000000000b', '8801800000001'),
  ('00000000-0000-0000-0000-00000000000c', '8801700000001'),
  ('00000000-0000-0000-0000-00000000000e', '8801700000002');
insert into batches (id, name, course_id, gender, teacher_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'Brothers', 'quran', 'brothers', '00000000-0000-0000-0000-00000000000b');
insert into batch_members values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000c');

create or replace function pg_temp.last_for(u text) returns text language sql as $$
  select title || ' | ' || body from public.push_outbox
  where (u)::uuid = any (user_ids) order by id desc limit 1
$$;

-- Anyone without a sign-in cannot register a phone
set role anon;
do $$ begin
  begin
    perform register_push_token('tok-anon-xxxxxxxxxxxxxxxxxxxxx');
    raise exception 'anon registered a token';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- Each person registers their phone
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select register_push_token('tok-admin-xxxxxxxxxxxxxxxxxxxx');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select register_push_token('tok-teacher-xxxxxxxxxxxxxxxxxx');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select register_push_token('tok-student-xxxxxxxxxxxxxxxxxx');
do $$ begin
  begin
    perform 1 from push_tokens;
    raise exception 'app can read push_tokens';
  exception when insufficient_privilege then null;
  end;
  begin
    perform push_enqueue(array[auth.uid()], 'spam', 'spam');
    raise exception 'app can queue notifications directly';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Student sends the teacher a message: only the teacher hears about it
insert into messages (from_id, to_id, text) values
  ('00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-00000000000b', 'Assalamu alaikum');
-- Student submits homework (made below by the teacher) later; first the teacher works
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
insert into homework (id, batch_id, title, kind, due_at) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', 'Surah Mulk', 'recitation', now() + interval '1 day');
insert into announcements (batch_id, title, author_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'Class moved', '00000000-0000-0000-0000-00000000000b');
insert into class_sessions (id, batch_id, title, starts_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Tajweed', now() + interval '10 minutes'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000b1', 'Later', now() + interval '3 hours'),
  ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-0000000000b1', 'Later', now() + interval '7 days 3 hours');
reset role;

do $$ begin
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000b') like '💬 Student | Assalamu alaikum',
    'teacher gets the message: ' || coalesce(pg_temp.last_for('00000000-0000-0000-0000-00000000000b'), 'nothing');
  assert (select count(*) from push_outbox where '00000000-0000-0000-0000-00000000000c' = any (user_ids)
          and title like '💬%') = 0, 'sender does not get their own message';
  assert (select count(*) from push_outbox where title = '📝 নতুন হোমওয়ার্ক'
          and user_ids = array['00000000-0000-0000-0000-00000000000c'::uuid]) = 1, 'student gets homework';
  assert (select count(*) from push_outbox where title = '📢 নতুন নোটিশ'
          and user_ids = array['00000000-0000-0000-0000-00000000000c'::uuid]) = 1,
    'batch notice goes to the student, not the teacher who posted it';
  assert (select count(*) from push_outbox where '00000000-0000-0000-0000-00000000000e' = any (user_ids)) = 0,
    'people without a phone registered (or outside the batch) get nothing';
  assert (select count(*) from push_outbox where title = '📅 নতুন ক্লাস') = 2, 'a weekly class is announced once';
  assert (select count(*) from test_pings) > 0, 'the send function was pinged';
end $$;

-- Student submits; teacher marks it
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
insert into submissions (homework_id, student_id, content) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000c', 'file');
insert into fee_payments (student_id, month, amount, method, transaction_id) values
  ('00000000-0000-0000-0000-00000000000c', '2026-12', 500, 'bkash', 'TX1');
reset role;
do $$ begin
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000b') = '📥 নতুন জমা | Student · Surah Mulk', 'teacher hears of the submission';
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000a') = '💳 নতুন ফি জমা | Student · ৳৫০০ · 2026-12', 'office hears of the payment';
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
update submissions set marks = 8 where student_id = '00000000-0000-0000-0000-00000000000c';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
update fee_payments set status = 'confirmed';
reset role;
do $$ begin
  assert (select count(*) from push_outbox where title = '⭐ নম্বর দেওয়া হয়েছে' and body = 'Surah Mulk: ৮/১০') = 1, 'student hears of marks';
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000c') = '✅ ফি গ্রহণ করা হয়েছে | 2026-12 · ৳৫০০', 'student hears the fee was accepted';
end $$;

-- A visitor applies for admission: the office hears
reset request.jwt.claim.sub;
set role anon;
insert into admission_requests (name, phone, course_id, gender) values ('New Kid', '8801700000009', 'quran', 'brothers');
reset role;
do $$ begin
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000a') = '🎓 নতুন ভর্তির আবেদন | New Kid', 'office hears of admissions';
end $$;

-- Teacher records hifz and sets a quiz
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
insert into hifz_records (student_id, kind, surah, from_ayah, to_ayah, grade) values
  ('00000000-0000-0000-0000-00000000000c', 'sabaq', 67, 1, 10, 'good');
insert into quizzes (batch_id, title, questions) values
  ('00000000-0000-0000-0000-0000000000b1', 'Tajweed quiz', '[]');
reset role;
do $$ begin
  assert (select count(*) from push_outbox where title = '📖 হিফজ রেকর্ড' and body = 'সবক: সূরা ৬৭, আয়াত ১–১০') = 1, 'student hears of hifz';
  assert pg_temp.last_for('00000000-0000-0000-0000-00000000000c') = '❓ নতুন কুইজ | Tajweed quiz', 'student hears of the quiz';
end $$;

-- Class reminders: only the class starting within 15 minutes, only once
reset request.jwt.claim.sub; -- runs from the timer, as nobody
select push_class_reminders();
select push_class_reminders();
do $$ begin
  assert (select count(*) from push_outbox where title = '⏰ ক্লাস শুরু হচ্ছে') = 1, 'one reminder';
  assert (select user_ids @> array['00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c']::uuid[]
          from push_outbox where title = '⏰ ক্লাস শুরু হচ্ছে'), 'teacher and student both reminded';
end $$;

-- A broken notification never blocks the real change
alter table push_outbox add constraint test_break check (title <> '📢 নতুন নোটিশ') not valid;
insert into announcements (batch_id, title, author_id) values
  (null, 'Eid holiday', '00000000-0000-0000-0000-00000000000a');
alter table push_outbox drop constraint test_break;
do $$ begin
  assert (select count(*) from announcements where title = 'Eid holiday') = 1, 'notice saved even though queuing failed';
end $$;

-- Signing out removes the phone; the send function takes rows off the queue
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select unregister_push_token('tok-student-xxxxxxxxxxxxxxxxxx');
reset role;
do $$ begin
  assert (select count(*) from push_tokens where user_id = '00000000-0000-0000-0000-00000000000c') = 0, 'token removed';
  assert (select count(*) from push_take(1000)) > 0, 'queue taken';
  assert (select count(*) from push_outbox) = 0, 'queue empty after taking';
end $$;

select 'ALL PUSH CHECKS PASSED';
