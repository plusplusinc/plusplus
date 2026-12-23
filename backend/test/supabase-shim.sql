-- What a Supabase project has before any migration, as far as the migration and its rules use
-- it: the API roles, auth.users, auth.uid() and auth.jwt() read from the request's claims as
-- PostgREST sets them. Tests only; a real project has all of this already.
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;

create schema auth;
create table auth.users (id uuid primary key);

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

grant usage on schema public, auth to anon, authenticated, service_role;
grant execute on all functions in schema auth to anon, authenticated, service_role;
-- No default grants on new tables: the project is made with "Grant API access to new tables
-- automatically" off, so a grant the migration leaves out fails here as it would there.
