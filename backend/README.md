# Backend

PlusPlus's server, in Supabase's project layout: a table of records and one of account settings
with row-level security, and an MCP server any AI app can connect to, read only. The app sends
nothing to it yet.

- `supabase/migrations/`: the tables, their rules, the functions the MCP server calls, and the
  access token hook that names the MCP server in an AI app's tokens. A project that has a
  migration keeps it: a change is a new migration.
- `supabase/functions/mcp/`: the MCP server, an edge function. `index.ts` is the only Deno file;
  the rest is web-standard `Request` and `Response`, so the tests run it under node.
- `contract/`: the record shapes the app uploads, with one fixture per kind.
- `consent/`: the page Supabase's OAuth server sends a person to, to sign in by an emailed link
  (Apple behind `APPLE_SIGN_IN`, off) and allow the AI app. It shows the app's name, the address
  it sends the person back to, the account, and each scope in plain words.
  `node consent/build.ts` writes `consent/dist/`: static files, supabase-js from the same
  origin, and `_headers` forbidding framing with a tight content security policy, for
  Cloudflare Workers (`consent/wrangler.jsonc`, no account id): workers.dev by default,
  `https://plusplus.fit/oauth/consent` only with `--env production`.
- `test/`: Postgres in memory (PGlite) with a stand-in for Supabase's roles and `auth` schema,
  the made-up seed, and the tests.

```sh
cd backend && npm install && npm test
```

`npm test` runs the database tests twice: with no default grants, and with Supabase's older
grant-everything defaults, so a missing revoke fails. The "Backend tests" job runs it on every PR
that changes `backend/`. The tests cannot show that Supabase's real tokens carry the claims the
server checks, that the access token hook runs, that Deno runs the same code, that the API
client's calls reach the functions, or that sign-in and the consent APIs work.

## Settings for a new project, in order

**MCP** means a tool of [Supabase's MCP server](https://supabase.com/docs/guides/getting-started/mcp)
can do it; **dashboard** names the page and control. No Supabase MCP tool changes auth settings.

1. Dashboard: Project Settings > JWT Keys: **Migrate JWT secret**, then **Rotate keys**, so
   tokens are signed with an asymmetric key (ES256). Skip if the page already shows one in use.
2. MCP `apply_migration`: each file in `supabase/migrations/`, in name order.
3. Dashboard: Authentication > Hooks: add the **Customize Access Token (JWT) Claims** hook,
   type Postgres, function `public.ai_app_audience`.
4. MCP `deploy_edge_function`: `supabase/functions/mcp/` as `mcp`, with JWT verification off
   (`verify_jwt = false`). It reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (else
   `SUPABASE_ANON_KEY`), which Supabase provides, and never a service key.
5. MCP `get_project_url` and `get_publishable_keys`, then
   `SUPABASE_URL=… SUPABASE_PUBLISHABLE_KEY=… node consent/build.ts` and, from `consent/`,
   `npx wrangler deploy` (Cloudflare, signed in as the maintainer). That serves only the
   workers.dev address it prints, `https://plusplus-consent.<subdomain>.workers.dev`, and leaves
   plusplus.fit alone.
6. Dashboard: Authentication > URL Configuration: **Site URL** that workers.dev address;
   **Redirect URLs** add it followed by `/oauth/consent**`.
7. Dashboard: Authentication > OAuth Server: on; **Authorization Path** `/oauth/consent`;
   **Allow Dynamic Registration** on. AI apps are then sent to the workers.dev page.
8. Dashboard: Authentication > Sign In / Providers > Email: on.
9. Dashboard: Organization > Team: **Invite** each tester's email. Supabase's built-in email
   sends only to team members, about two emails an hour for the whole project, best effort. Its
   email carries a link and no code, and its templates can't be changed without your own SMTP;
   a link lasts an hour, one request a minute.
10. MCP `execute_sql`: the made-up seed, once testers have signed in (below).

For real use, `npx wrangler deploy --env production` routes `https://plusplus.fit/oauth/consent`
to the page, and step 6's addresses change to plusplus.fit. Apple later: Authentication > Sign
In / Providers > Apple with a Services ID and key, then rebuild with `APPLE_SIGN_IN=true`.

Sign-in keeps the authorization request: the link and Apple both return to the same consent
address, `authorization_id` included. The link signs in only in the browser that asked for it,
which the page says.

The server asks AI apps for the scope `openid` alone (`scopes_supported` in its metadata and
`scope` in its 401), as the MCP spec's scope selection says a client should use; a client may
still ask for more, and the page names each scope it asks for.

## Before any real data

Try these on a deployed project with a token an AI app got, expecting:

- Supabase's auth API refuses it: `PUT /auth/v1/user` and `POST /auth/v1/logout` answer 403.
- The Data API accepts the hook's `aud` list and follows the access switch.
- Switching the account's access off stops reads on the next call.
- Removing the app's approval stops reads on the next call, through the MCP server (401) and the
  Data API (no rows), not when the token expires: the policies check that the token's session is
  still in `auth.sessions`, Supabase Auth's own table
  (`supabase/migrations/20261224000000_ai_session_live.sql`). If Supabase changes that table,
  AI apps' reads fail until the function is updated.

## Loading made-up training

Once one or two people have signed in, run the seed for their user ids in the SQL editor or
through `execute_sql`:

```sh
node test/seed.ts <first user id> [<second user id>] | pbcopy
```

It sets their time zones and switches the AI connection on for them. Access is otherwise set by
hand: `insert into ai_access (owner, allowed) values ('<user id>', true)`.
