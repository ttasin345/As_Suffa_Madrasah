-- Minimal stand-in for the parts of Supabase the migration relies on (test only).
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), phone text unique);
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create publication supabase_realtime;
create role authenticated; create role anon;
grant usage on schema auth to anon, authenticated;
