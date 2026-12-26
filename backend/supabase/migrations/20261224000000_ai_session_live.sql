-- A removed approval stops an AI app's reads at once, not when its current token expires (up
-- to an hour). Removing an approval deletes the app's row in auth.sessions (and marks the
-- consent revoked in auth.oauth_consents). The session row is the signal used here: the token
-- names it (`session_id`), so one primary-key lookup answers for this token, and it also ends
-- on sign-out everywhere and on a session's time limit, which the consent does not.
--
-- This reads Supabase Auth's own table, auth.sessions (columns id, user_id, oauth_client_id,
-- not_after, from Supabase Auth's migrations), which Supabase may change. If it can't be read,
-- or a column is gone, the function errors and the request fails: closed, not open.

-- Whether the caller's token is an AI app's whose session is still live: the session the
-- token names, for the token's own user and client, not past its time limit. Security definer
-- so it can read auth.sessions, and only ever the caller's own row.
create function public.ai_session_live()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.sessions s
    where s.id = nullif(auth.jwt() ->> 'session_id', '')::uuid
      and s.user_id = auth.uid()
      and s.oauth_client_id::text = auth.jwt() ->> 'client_id'
      and (s.not_after is null or s.not_after > now())
  )
$$;

revoke all on function public.ai_session_live() from public, anon, authenticated;
grant execute on function public.ai_session_live() to authenticated;

-- The MCP server's one question about access: 'revoked' when the approval or the session is
-- gone, 'off' when the account's AI connection is off, else 'on'.
create function public.ai_access_state()
returns text
language sql
stable
security invoker
set search_path = ''
as $$
  select case
    when not public.ai_session_live() then 'revoked'
    when not public.ai_connection_allowed() then 'off'
    else 'on'
  end
$$;

revoke all on function public.ai_access_state() from public, anon, authenticated;
grant execute on function public.ai_access_state() to authenticated;

-- Each table's restrictive read policy for AI apps is now the same rule the MCP server checks,
-- so the database API stops with it. On records it also keeps to what the consent page names,
-- saved workouts, the workouts done, and created exercises, and never a deleted one, even for an
-- AI app that calls the database API directly.
do $$
declare
  t text;
  more text;
begin
  foreach t in array array['records', 'ai_access', 'account_settings'] loop
    more := case t
      when 'records' then ' and deleted_at is null and kind in (''workout'', ''workoutSession'', ''exercise'')'
      else ''
    end;
    execute format('drop policy "AI apps read only with access" on public.%I', t);
    execute format(
      'create policy "AI apps read only with access" on public.%I as restrictive for select to authenticated
         using (not (select public.is_ai_app()) or ((select public.ai_access_state()) = ''on''%s))', t, more);
  end loop;
end
$$;
