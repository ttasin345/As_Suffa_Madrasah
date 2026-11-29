-- Checks 0006_office.sql: cash payments by the office, and one attempt per quiz.
-- See supabase/tests/README.md for how to run it.
\set ON_ERROR_STOP 1
grant usage on schema public to anon, authenticated;
grant all on all tables in schema public to anon, authenticated;
grant execute on all functions in schema public to anon, authenticated;

update allowed_people set phone = '8801900000001' where role = 'admin';
insert into allowed_people (phone, name, role) values
  ('8801800000001', 'Teacher', 'teacher'),
  ('8801700000001', 'Student', 'student');
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-00000000000a', '8801900000001'),
  ('00000000-0000-0000-0000-00000000000b', '8801800000001'),
  ('00000000-0000-0000-0000-00000000000c', '8801700000001');
-- Everyone has a phone registered, so notifications are queued.
insert into push_tokens (token, user_id) values
  ('token-office-0000000000000', '00000000-0000-0000-0000-00000000000a'),
  ('token-teacher-000000000000', '00000000-0000-0000-0000-00000000000b'),
  ('token-student-000000000000', '00000000-0000-0000-0000-00000000000c');
insert into batches (id, name, course_id, gender, teacher_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'Sisters', 'alema', 'sisters', '00000000-0000-0000-0000-00000000000b');
insert into batch_members values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000c');
insert into quizzes (id, batch_id, title, questions) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'Q',
   '[{"question":"a","options":["x","y"]},{"question":"b","options":["x","y"]}]');
insert into quiz_answers values ('00000000-0000-0000-0000-0000000000d1', '{1,0}');

-- ---------- the student ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';

-- Reporting a bKash payment still works, as pending.
insert into fee_payments (student_id, month, amount, method, transaction_id)
values (auth.uid(), 'নভেম্বর ২০২৬', 500, 'bkash', 'TX1');

do $$ begin
  -- Cannot mark their own payment as confirmed.
  begin
    insert into fee_payments (student_id, month, amount, method, transaction_id, status)
    values (auth.uid(), 'ডিসেম্বর ২০২৬', 500, 'cash', 'FAKE', 'confirmed');
    raise exception 'student confirmed their own payment';
  exception when insufficient_privilege then null; end;
end $$;

-- First attempt is marked, a second is refused and the first score stays.
do $$ declare s int; begin
  s := submit_quiz('00000000-0000-0000-0000-0000000000d1', '{1,0}');
  assert s = 2, 'quiz marked';
  begin
    perform submit_quiz('00000000-0000-0000-0000-0000000000d1', '{0,1}');
    raise exception 'second attempt was allowed';
  exception when raise_exception then
    if sqlerrm <> 'quiz already taken' then raise; end if;
  end;
  assert (select score from quiz_attempts where quiz_id = '00000000-0000-0000-0000-0000000000d1') = 2,
    'first score kept';
end $$;
reset role;

-- ---------- a teacher ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  begin
    insert into fee_payments (student_id, month, amount, method, transaction_id, status)
    values ('00000000-0000-0000-0000-00000000000c', 'নভেম্বর ২০২৬', 500, 'cash', 'CASH-T', 'confirmed');
    raise exception 'teacher recorded a payment';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

-- ---------- the office ----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into fee_payments (student_id, month, amount, method, transaction_id, status)
values ('00000000-0000-0000-0000-00000000000c', 'অক্টোবর ২০২৬', 500, 'cash', 'CASH-1', 'confirmed');
do $$ begin
  begin
    insert into fee_payments (student_id, month, amount, method, transaction_id, status)
    values ('00000000-0000-0000-0000-00000000000c', 'অক্টোবর ২০২৬', 500, 'card', 'CARD-1', 'confirmed');
    raise exception 'unknown method accepted';
  exception when check_violation then null; end;
end $$;
reset role;

do $$ begin
  assert (select count(*) from fee_payments where method = 'cash' and status = 'confirmed') = 1, 'cash fee saved';
  -- The student hears it was received; the office is not told about its own entry.
  assert (select title from push_outbox where '00000000-0000-0000-0000-00000000000c' = any (user_ids)
          order by id desc limit 1) = '✅ ফি গ্রহণ করা হয়েছে', 'student told about the cash fee';
  assert (select count(*) from push_outbox where body like '%অক্টোবর%'
          and '00000000-0000-0000-0000-00000000000a' = any (user_ids)) = 0, 'office not told about its own entry';
  -- The bKash report still reached the office.
  assert (select count(*) from push_outbox where title = '💳 নতুন ফি জমা') = 1, 'office told about the bKash report';
end $$;

select 'ALL OFFICE CHECKS PASSED';
