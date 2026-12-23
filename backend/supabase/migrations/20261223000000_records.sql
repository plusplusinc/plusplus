-- A person's stored rows, one record each, as versioned JSON documents in the shapes
-- contract.md gives. The app's own store changes shape often, so a record holds a document and
-- its format number, not a column per field.
create table public.records (
  owner uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null
    check (kind in ('workout', 'workoutSession', 'exercise', 'customization', 'equipment', 'weekPlan')),
  -- The stored row's own id as text: a UUID, "created:<uuid>", "equipment:<uuid>", or, for a
  -- customization, its built-in's slug.
  key text not null,
  -- The payload's format, per kind, from 1.
  format integer not null check (format > 0),
  -- Apple Health's id for a workout never leaves the phone.
  payload jsonb not null check (not (payload ? 'healthWorkoutID')),
  updated_at timestamptz not null default now(),
  -- Set when the person deleted it in the app; the last payload stays.
  deleted_at timestamptz,
  primary key (owner, kind, key)
);

-- Whether a person's account may use the AI connection. Only an administrator writes it: a
-- signed-in person can read their own row and change nothing.
create table public.ai_access (
  owner uuid primary key references auth.users (id) on delete cascade,
  allowed boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.records enable row level security;
alter table public.ai_access enable row level security;

-- Supabase grants every role everything on new tables by default. Take it all back, then grant
-- only what a signed-in person needs. Signed out (anon) gets nothing at all.
revoke all on public.records, public.ai_access from anon, authenticated;
grant select, insert, update, delete on public.records to authenticated;
grant select on public.ai_access to authenticated;

-- Whether the signed-in person's account has the AI connection switched on.
create function public.ai_connection_allowed()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(
    (select allowed from public.ai_access where owner = (select auth.uid())),
    false
  )
$$;

-- A token an AI app got through the OAuth server carries the app's client_id; the app's own
-- sign-in does not. An AI app's token reads only with access on, and never writes, so these
-- rules hold even if it skips the MCP server and calls the database API directly.
create policy "Read own records" on public.records
  for select to authenticated
  using (
    owner = (select auth.uid())
    and ((select auth.jwt() ->> 'client_id') is null or (select public.ai_connection_allowed()))
  );

create policy "Add own records" on public.records
  for insert to authenticated
  with check (owner = (select auth.uid()) and (select auth.jwt() ->> 'client_id') is null);

create policy "Change own records" on public.records
  for update to authenticated
  using (owner = (select auth.uid()) and (select auth.jwt() ->> 'client_id') is null)
  with check (owner = (select auth.uid()) and (select auth.jwt() ->> 'client_id') is null);

create policy "Delete own records" on public.records
  for delete to authenticated
  using (owner = (select auth.uid()) and (select auth.jwt() ->> 'client_id') is null);

create policy "Read own access" on public.ai_access
  for select to authenticated
  using (owner = (select auth.uid()));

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

-- What the MCP server reads: the signed-in person's records of these kinds that are not deleted.
-- Security invoker, so the rules above decide what it sees.
create function public.read_records(kinds text[])
returns table (kind text, key text, format integer, payload jsonb)
language sql
stable
security invoker
set search_path = ''
as $$
  select r.kind, r.key, r.format, r.payload
  from public.records r
  where r.kind = any (kinds) and r.deleted_at is null
$$;

revoke all on function public.ai_connection_allowed(), public.read_records(text[]),
  public.touch_updated_at() from public, anon;
grant execute on function public.ai_connection_allowed(), public.read_records(text[])
  to authenticated;
