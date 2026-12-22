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
-- Supabase'deki auth.users sütunları (kullanıcı ekleme fonksiyonu hepsini doldurur)
create table auth.users (instance_id uuid, id uuid primary key, aud varchar(255), role varchar(255), email varchar(255),
                         encrypted_password varchar(255), email_confirmed_at timestamptz, created_at timestamptz default now(),
                         updated_at timestamptz, last_sign_in_at timestamptz, raw_app_meta_data jsonb, raw_user_meta_data jsonb,
                         confirmation_token varchar(255), recovery_token varchar(255), email_change_token_new varchar(255),
                         email_change varchar(255), email_change_token_current varchar(255) default '',
                         reauthentication_token varchar(255) default '', phone_change text default '',
                         phone_change_token varchar(255) default '', is_sso_user boolean not null default false,
                         is_anonymous boolean not null default false);
create table auth.identities (id uuid primary key default gen_random_uuid(), provider_id text not null,
                              user_id uuid not null references auth.users on delete cascade, identity_data jsonb not null,
                              provider text not null, last_sign_in_at timestamptz, created_at timestamptz, updated_at timestamptz,
                              unique (provider_id, provider));
create table auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid references auth.users on delete cascade);
create schema extensions;
create extension pgcrypto with schema extensions;
insert into auth.users(id,email) values ('11111111-1111-1111-1111-111111111111','mehmet@ticari.app'),('22222222-2222-2222-2222-222222222222','yabanci@ornek.com'),
  ('33333333-3333-3333-3333-333333333333','admin@ticari.app');
insert into auth.sessions(user_id) values ('11111111-1111-1111-1111-111111111111');
