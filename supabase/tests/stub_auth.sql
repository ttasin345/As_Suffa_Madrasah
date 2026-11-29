-- Minimal stand-in for the parts of Supabase the migration relies on (test only).
create schema auth;
-- Rows inserted with only a phone count as a confirmed phone sign-in, like the older tests expect.
create table auth.users (id uuid primary key default gen_random_uuid(), phone text unique,
  phone_confirmed_at timestamptz default now(), email text unique, email_confirmed_at timestamptz);
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create publication supabase_realtime;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon; end if;
end $$;
grant usage on schema auth to anon, authenticated;
-- Stand-in for pg_net (used by 0005_push.sql): remembers each ping.
create schema if not exists net;
create table if not exists public.test_pings (url text, at timestamptz default now());
create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}',
  headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint
language sql as $$ insert into public.test_pings (url) values (url) returning 1::bigint $$;
