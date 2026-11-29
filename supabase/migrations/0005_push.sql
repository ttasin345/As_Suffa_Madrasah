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
