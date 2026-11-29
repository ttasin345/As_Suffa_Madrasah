-- Checks the access rules on a plain Postgres with a stub auth schema.
-- See supabase/tests/README.md for how to run it.
\set ON_ERROR_STOP 1
grant usage on schema public to anon, authenticated;
grant all on all tables in schema public to anon, authenticated;
grant execute on all functions in schema public to anon, authenticated;

update allowed_people set phone = '8801900000001' where role = 'admin';
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-00000000000a', '8801900000001');
insert into allowed_people (phone, name, role) values ('8801800000001', 'Teacher', 'teacher');
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-00000000000b', '8801800000001');
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-00000000000f', '8801111111111'); -- not allowed
insert into batches (id, name, course_id, gender, teacher_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'Brothers', 'quran', 'brothers', '00000000-0000-0000-0000-00000000000b'),
  ('00000000-0000-0000-0000-0000000000b2', 'Sisters', 'alema', 'sisters', null);

do $$ begin
  assert (select count(*) from profiles) = 2, 'only allowed people get profiles';
end $$;

-- A visitor applies for admission
set role anon;
insert into admission_requests (name, phone, course_id, gender) values ('Student', '8801700000001', 'quran', 'brothers');
reset role;

-- Office approves it
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select approve_admission((select id from admission_requests limit 1), '00000000-0000-0000-0000-0000000000b1');
insert into homework (id, batch_id, title, kind, due_at) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', 'HW', 'recitation', now() + interval '1 day');
insert into quizzes (id, batch_id, title, questions) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'Q', '[{"question":"a","options":["x","y"]},{"question":"b","options":["x","y"]}]');
insert into quiz_answers values ('00000000-0000-0000-0000-0000000000d1', '{1,0}');
reset role;

-- The approved student signs in for the first time
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-00000000000c', '8801700000001');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  assert (select count(*) from batches) = 1, 'student sees only own batch';
  assert (select count(*) from profiles) = 3, 'student sees self, own teacher and office only';
  assert (select count(*) from homework) = 1, 'student sees own homework';
  assert (select count(*) from quiz_answers) = 0, 'student cannot read quiz answers';
  assert (select count(*) from admission_requests) = 0, 'student cannot read admissions';
end $$;
insert into submissions (homework_id, student_id, content) values ('00000000-0000-0000-0000-0000000000c1', auth.uid(), 'rec.m4a');
select submit_quiz('00000000-0000-0000-0000-0000000000d1', '{1,1}') as quiz_score;
insert into messages (from_id, to_id, text) values (auth.uid(), '00000000-0000-0000-0000-00000000000b', 'salam');
insert into fee_payments (student_id, month, amount, method, transaction_id) values (auth.uid(), 'Dec', 500, 'bkash', 'TX1');

-- Things a student must NOT be able to do
do $$ begin
  begin
    update submissions set marks = 10;
    assert (select marks from submissions) is null, 'student cannot mark own work';
  exception when others then null; end;
  begin
    insert into fee_payments (student_id, month, amount, method, transaction_id, status) values (auth.uid(), 'Jan', 500, 'bkash', 'TX2', 'confirmed');
    raise exception 'student confirmed own payment';
  exception when insufficient_privilege then null; end;
  begin
    insert into messages (from_id, to_id, text) values (auth.uid(), '00000000-0000-0000-0000-00000000000f', 'hi');
    raise exception 'student messaged a stranger';
  exception when insufficient_privilege then null; end;
end $$;

-- Teacher marks the work
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
update submissions set marks = 8, feedback = 'good';
do $$ begin
  assert (select marks from submissions) = 8, 'teacher can mark';
  assert (select count(*) from fee_payments) = 0, 'teacher cannot see fees';
end $$;

-- Office confirms the payment
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
update fee_payments set status = 'confirmed';
do $$ begin
  assert (select status from fee_payments) = 'confirmed', 'office confirms fees';
end $$;
reset role;
-- Hifz progress: the teacher records, the student only reads
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
insert into hifz_records (student_id, kind, surah, from_ayah, to_ayah, grade)
  values ('00000000-0000-0000-0000-00000000000c', 'sabaq', 78, 1, 10, 'good');
do $$ begin
  assert (select recorded_by from hifz_records) = '00000000-0000-0000-0000-00000000000b', 'recorder is filled in';
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  assert (select count(*) from hifz_records) = 1, 'student sees own hifz';
  begin
    insert into hifz_records (student_id, kind, surah, from_ayah, to_ayah, grade)
      values (auth.uid(), 'sabaq', 1, 1, 7, 'excellent');
    raise exception 'student recorded own hifz';
  exception when insufficient_privilege then null; end;
  update hifz_records set grade = 'excellent';
  assert (select grade from hifz_records) = 'good', 'student cannot change hifz';
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  assert (select week_ayahs from hifz_leaderboard('00000000-0000-0000-0000-0000000000b1')) = 10, 'leaderboard counts the week';
  begin
    perform hifz_leaderboard('00000000-0000-0000-0000-0000000000b2');
    raise exception 'student saw another batch leaderboard';
  exception when insufficient_privilege then null; end;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
do $$ begin
  assert (select count(*) from hifz_records) = 0, 'stranger sees no hifz';
end $$;
reset role;
select 'ALL RLS CHECKS PASSED';
