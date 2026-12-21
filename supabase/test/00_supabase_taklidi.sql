do $$ begin create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls; exception when duplicate_object then null; end $$;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to anon, authenticated;
grant usage on schema public to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;
-- supabase default privileges
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
create table auth.users (id uuid primary key, email text, created_at timestamptz default now(), last_sign_in_at timestamptz,
                         encrypted_password text, updated_at timestamptz);
create table auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid);
create schema extensions;
create extension pgcrypto with schema extensions;
insert into auth.users(id,email) values ('11111111-1111-1111-1111-111111111111','mehmet@ticari.app'),('22222222-2222-2222-2222-222222222222','yabanci@ornek.com'),
  ('33333333-3333-3333-3333-333333333333','admin@ticari.app');
insert into auth.sessions(user_id) values ('11111111-1111-1111-1111-111111111111');
