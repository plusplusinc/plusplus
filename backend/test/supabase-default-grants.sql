-- Supabase's default privileges for a project made with "Grant API access to new tables
-- automatically" on: every API role gets everything on new tables, functions, and sequences in
-- public. The migration's revokes must hold against these too.
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
