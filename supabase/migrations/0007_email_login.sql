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
