-- Minimal stand-in for the parts of Supabase the migration relies on (test only).
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), phone text unique);
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create publication supabase_realtime;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon; end if;
end $$;
grant usage on schema auth to anon, authenticated;
