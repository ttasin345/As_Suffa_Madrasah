-- Checks 0007_email_login.sql: signing in with an email code or Google.
-- See supabase/tests/README.md for how to run it.
\set ON_ERROR_STOP 1
grant usage on schema public to anon, authenticated;
grant all on all tables in schema public to anon, authenticated;
grant execute on all functions in schema public to anon, authenticated;

update allowed_people set phone = '8801900000001', email = 'office@example.com' where role = 'admin';
insert into batches (id, name, course_id, gender) values
  ('00000000-0000-0000-0000-0000000000b1', 'Sisters', 'alema', 'sisters');
insert into allowed_people (phone, name, role, email, batch_id) values
  ('8801800000001', 'Teacher', 'teacher', 'teacher@example.com', null),
  ('8801700000001', 'Student', 'student', 'student@example.com', '00000000-0000-0000-0000-0000000000b1'),
  ('8801700000002', 'Phone first', 'student', 'both@example.com', null);

do $$ begin
  -- Emails must be stored in lower case.
  begin
    insert into allowed_people (phone, name, role, email) values ('8801700000009', 'x', 'student', 'Ali@Example.com');
    raise exception 'upper case email accepted';
  exception when check_violation then null; end;
  -- The same email cannot be given to two people.
  begin
    insert into allowed_people (phone, name, role, email) values ('8801700000009', 'x', 'student', 'teacher@example.com');
    raise exception 'duplicate email accepted';
  exception when unique_violation then null; end;
end $$;

-- Google sign-in: the user arrives with a confirmed email (any letter case).
insert into auth.users (id, phone, phone_confirmed_at, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000000b', null, null, 'Teacher@Example.com', now());

-- Email code: asked for first (not confirmed yet), confirmed when the code is typed.
insert into auth.users (id, phone, phone_confirmed_at, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000000c', null, null, 'student@example.com', null);

do $$ begin
  assert (select role from profiles where id = '00000000-0000-0000-0000-00000000000b') = 'teacher', 'google sign-in gets the teacher account';
  assert (select phone from profiles where id = '00000000-0000-0000-0000-00000000000b') = '8801800000001', 'phone copied from the office entry';
  assert (select email from profiles where id = '00000000-0000-0000-0000-00000000000b') = 'teacher@example.com', 'email saved on the profile';
  assert not exists (select 1 from profiles where id = '00000000-0000-0000-0000-00000000000c'), 'asking for a code does not claim the account';
end $$;

update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-00000000000c';
-- A later update (e.g. signing in again) changes nothing.
update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-00000000000c';

do $$ begin
  assert (select role from profiles where id = '00000000-0000-0000-0000-00000000000c') = 'student', 'email code gets the student account';
  assert (select count(*) from batch_members where student_id = '00000000-0000-0000-0000-00000000000c'
          and batch_id = '00000000-0000-0000-0000-0000000000b1') = 1, 'student joins the first batch once';
end $$;

-- Phone sign-in still works, and only once the code is confirmed.
insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-00000000000d', '8801700000002', null);
do $$ begin
  assert not exists (select 1 from profiles where id = '00000000-0000-0000-0000-00000000000d'), 'unconfirmed phone gets nothing';
end $$;
update auth.users set phone_confirmed_at = now() where id = '00000000-0000-0000-0000-00000000000d';
do $$ begin
  assert (select name from profiles where id = '00000000-0000-0000-0000-00000000000d') = 'Phone first', 'phone sign-in still works';
end $$;

-- The same person then tries Google: no second account, no error, and they are told why.
insert into auth.users (id, phone, phone_confirmed_at, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000000e', null, null, 'both@example.com', now());
-- Someone the office never added.
insert into auth.users (id, phone, phone_confirmed_at, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000000f', null, null, 'stranger@example.com', now());
do $$ begin
  assert not exists (select 1 from profiles where id = '00000000-0000-0000-0000-00000000000e'), 'no duplicate account';
  assert not exists (select 1 from profiles where id = '00000000-0000-0000-0000-00000000000f'), 'stranger gets nothing';
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$ begin assert public.my_sign_in_problem() = 'taken', 'told the account was opened another way'; end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
do $$ begin assert public.my_sign_in_problem() = 'unknown', 'stranger just told not approved'; end $$;
reset role;

-- An admission with an email: approving it lets that email sign in.
insert into admission_requests (id, name, phone, course_id, gender, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'New', '8801700000005', 'quran', 'brothers', 'new@example.com');
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-00000000000a', '8801900000001');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.approve_admission('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1');
reset role;
insert into auth.users (id, phone, phone_confirmed_at, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-000000000010', null, null, 'new@example.com', now());
do $$ begin
  assert (select email from allowed_people where phone = '8801700000005') = 'new@example.com', 'admission email kept';
  assert (select name from profiles where id = '00000000-0000-0000-0000-000000000010') = 'New', 'approved applicant signs in by email';
end $$;

select 'ALL EMAIL LOGIN CHECKS PASSED';
