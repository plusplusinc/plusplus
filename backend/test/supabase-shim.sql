-- What a Supabase project has before any migration, as far as the migration and its rules use
-- it: the API roles and Auth's own, auth.users, and auth.uid() and auth.jwt() read from the
-- request's claims as PostgREST sets them. No default grants on new tables, as in a project made
-- with "Grant API access to new tables automatically" off; supabase-default-grants.sql adds
-- real Supabase's older defaults for the second run. Tests only.
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
create role supabase_auth_admin nologin noinherit;

create schema auth;
create table auth.users (id uuid primary key);
-- Supabase Auth's tables for OAuth apps, with only the columns the migrations read. Removing an
-- app's approval deletes its sessions and marks the consent revoked.
create table auth.oauth_clients (id uuid primary key, client_name text);
create table auth.sessions (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  oauth_client_id uuid references auth.oauth_clients (id) on delete cascade,
  not_after timestamptz
);
create table auth.oauth_consents (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id uuid not null references auth.oauth_clients (id) on delete cascade,
  scopes text not null,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz
);

create function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')
  )::jsonb
$$;

create function auth.uid() returns uuid language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;

grant usage on schema public, auth to anon, authenticated, service_role, supabase_auth_admin;
grant execute on all functions in schema auth to anon, authenticated, service_role;
