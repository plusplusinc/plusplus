-- A person's stored rows, one record each, as versioned JSON documents in the shapes
-- contract/README.md gives; the account's time zone; and whether the account may use the AI
-- connection. Every table grants exactly what it needs and turns row-level security on itself,
-- whatever the project's settings for new tables.

-- A token an AI app got through the OAuth server carries the app's client_id; the app's own
-- sign-in does not.
create function public.is_ai_app()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((select auth.jwt() ->> 'client_id'), '') <> ''
$$;

create table public.records (
  owner uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null
    check (kind in ('workout', 'workoutSession', 'exercise', 'customization', 'equipment', 'weekPlan')),
  -- The stored row's own id as text: a UUID, "created:<uuid>", "equipment:<uuid>", or, for a
  -- customization, its built-in's slug.
  key text not null check (char_length(key) between 1 and 200),
  -- The payload's format, per kind, from 1.
  format integer not null check (format > 0),
  payload jsonb not null
    constraint payload_size check (octet_length(payload::text) <= 262144)
    -- Apple Health's id for a workout never leaves the phone, at any depth.
    constraint no_health_ids check (not jsonb_path_exists(payload, 'strict $.**.healthWorkoutID')),
  updated_at timestamptz not null default now(),
  -- Set when the person deleted it in the app; the last payload stays.
  deleted_at timestamptz,
  primary key (owner, kind, key)
);

-- When a session started, for reading a range of them; null for other kinds and for a value
-- that isn't a time, so one bad document never fails a read.
create function public.started_at(kind text, payload jsonb)
returns timestamptz
language plpgsql
immutable
set search_path = ''
as $$
begin
  if kind <> 'workoutSession' then
    return null;
  end if;
  return (payload ->> 'startedAt')::timestamptz;
exception when others then
  return null;
end
$$;

create index records_started on public.records (owner, public.started_at(kind, payload));

-- Whether a person's account may use the AI connection. Only an administrator writes it.
create table public.ai_access (
  owner uuid primary key references auth.users (id) on delete cascade,
  allowed boolean not null default false,
  updated_at timestamptz not null default now()
);

-- The account's IANA time zone, which the app upserts and the AI app's answers show dates in.
-- One row per account, not a field on each session, so travel changes one row, not every
-- session's document.
create table public.account_settings (
  owner uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  time_zone text not null check (char_length(time_zone) <= 64),
  updated_at timestamptz not null default now()
);

alter table public.records enable row level security;
alter table public.ai_access enable row level security;
alter table public.account_settings enable row level security;

revoke all on public.records, public.ai_access, public.account_settings from public, anon, authenticated;
grant select, insert, update, delete on public.records to authenticated;
grant select on public.ai_access to authenticated;
grant select, insert, update on public.account_settings to authenticated;

-- Whether the signed-in person's account has the AI connection switched on. Security definer,
-- reading only the caller's own row, so the policies below can call it without recursing.
create function public.ai_connection_allowed()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select allowed from public.ai_access where owner = (select auth.uid())),
    false
  )
$$;

-- What each table allows the signed-in person: their own rows.
create policy "Own records" on public.records
  for all to authenticated
  using (owner = (select auth.uid()))
  with check (owner = (select auth.uid()));

create policy "Own access, read" on public.ai_access
  for select to authenticated
  using (owner = (select auth.uid()));

create policy "Own settings" on public.account_settings
  for all to authenticated
  using (owner = (select auth.uid()))
  with check (owner = (select auth.uid()));

-- And on every table, whatever else allows: an AI app's token reads only with access on, and
-- never writes. Restrictive, one per command, so a later permissive policy can't widen them.
-- They hold even if an AI app skips the MCP server and calls the database API directly.
do $$
declare
  t text;
begin
  foreach t in array array['records', 'ai_access', 'account_settings'] loop
    execute format(
      'create policy "AI apps read only with access" on public.%I as restrictive for select to authenticated
         using (not (select public.is_ai_app()) or (select public.ai_connection_allowed()))', t);
    execute format(
      'create policy "AI apps never add" on public.%I as restrictive for insert to authenticated
         with check (not (select public.is_ai_app()))', t);
    execute format(
      'create policy "AI apps never change" on public.%I as restrictive for update to authenticated
         using (not (select public.is_ai_app())) with check (not (select public.is_ai_app()))', t);
    execute format(
      'create policy "AI apps never delete" on public.%I as restrictive for delete to authenticated
         using (not (select public.is_ai_app()))', t);
  end loop;
end
$$;

create function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end
$$;

create trigger records_touch before update on public.records
  for each row execute function public.touch_updated_at();
create trigger account_settings_touch before update on public.account_settings
  for each row execute function public.touch_updated_at();

-- The most records one account keeps: generous, years of daily training.
create function public.records_cap()
returns integer
language sql
immutable
set search_path = ''
as $$ select 50000 $$;

-- Checked once per statement, after it, over the rows it added: an upsert that changes an
-- existing record (an edit, or a delete's deleted_at) adds none, so an account at the cap can
-- still edit and delete. Each account the statement added to is counted once, not per row.
create function public.limit_records()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.records
    where owner in (select distinct owner from added)
    group by owner
    having count(*) > public.records_cap()
  ) then
    raise exception 'This account would hold more than % records, the most PlusPlus keeps.', public.records_cap()
      using errcode = 'P0001', hint = 'Contact PlusPlus support.';
  end if;
  return null;
end
$$;

create trigger records_limit after insert on public.records
  referencing new table as added
  for each statement execute function public.limit_records();

-- The signed-in person's time zone, nil when the app has set none.
create function public.account_time_zone()
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select time_zone from public.account_settings where owner = (select auth.uid())
$$;

-- What the MCP server reads: the signed-in person's records of these kinds that are not
-- deleted, sessions only where they started in [started_from, started_before) when given, in a
-- fixed order so the server can page through them. Security invoker, so the policies decide.
create function public.read_records(
  kinds text[],
  started_from timestamptz default null,
  started_before timestamptz default null
)
returns table (kind text, key text, format integer, payload jsonb)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.kind, r.key, r.format, r.payload
  from public.records r
  where r.kind = any (kinds)
    and r.deleted_at is null
    and (
      r.kind <> 'workoutSession'
      or (
        (started_from is null or public.started_at(r.kind, r.payload) >= started_from)
        and (started_before is null or public.started_at(r.kind, r.payload) < started_before)
      )
    )
  order by r.kind, public.started_at(r.kind, r.payload), r.key
$$;

-- Supabase Auth's custom access token hook: a token issued to an AI app through the OAuth
-- server also names the MCP server as its audience, so the MCP server accepts only tokens meant
-- for it. "authenticated" stays in the list for the database API. The app's own sign-in tokens
-- are left as they are.
create function public.ai_app_audience(event jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  claims jsonb := event -> 'claims';
begin
  if coalesce(claims ->> 'client_id', '') <> '' then
    claims := jsonb_set(claims, '{aud}', jsonb_build_array(
      'authenticated',
      replace(claims ->> 'iss', '/auth/v1', '/functions/v1/mcp')
    ));
  end if;
  return jsonb_build_object('claims', claims);
end
$$;

revoke all on function public.is_ai_app(), public.ai_connection_allowed(), public.read_records(text[], timestamptz, timestamptz),
  public.account_time_zone(), public.touch_updated_at(), public.limit_records(), public.ai_app_audience(jsonb),
  public.started_at(text, jsonb), public.records_cap() from public, anon, authenticated;
grant execute on function public.is_ai_app(), public.ai_connection_allowed(), public.read_records(text[], timestamptz, timestamptz),
  public.account_time_zone(), public.started_at(text, jsonb), public.records_cap() to authenticated;
grant execute on function public.ai_app_audience(jsonb) to supabase_auth_admin;
