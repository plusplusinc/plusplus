# Backend

PlusPlus's server, in Supabase's project layout: a table of records and one of account settings
with row-level security, and an MCP server any AI app can connect to, read only. Nothing here
is deployed yet.

- `supabase/migrations/`: the tables, their rules, the functions the MCP server calls, and the
  access token hook that names the MCP server in an AI app's tokens.
- `supabase/functions/mcp/`: the MCP server, an edge function. `index.ts` is the only Deno file;
  the rest is web-standard `Request` and `Response`, so the tests run it under node.
- `contract/`: the record shapes the app uploads, with one fixture per kind.
- `consent/`: the page Supabase's OAuth server sends a person to, to sign in by an emailed code
  or link (Apple behind `APPLE_SIGN_IN`, off) and allow the AI app. It shows the app's name,
  the address it sends the person back to, the account, and each scope in plain words.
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
grant-everything defaults, so a missing revoke fails. The tests cannot show that Supabase's
real tokens carry the claims the server checks, that the access token hook runs, that Deno runs
the same code, that the API client's calls reach the functions, or that sign-in and the consent
APIs work. Those need a deployed project.

## Settings for a new project, in order

**MCP** means a tool of [Supabase's MCP server](https://supabase.com/docs/guides/getting-started/mcp)
can do it; **dashboard** names the page and control. No Supabase MCP tool changes auth settings.

1. Dashboard: Project Settings > JWT Keys: **Migrate JWT secret**, then **Rotate keys**, so
   tokens are signed with an asymmetric key (ES256). Skip if the page already shows one in use.
2. MCP `apply_migration`: `supabase/migrations/20261223000000_records.sql`.
3. Dashboard: Authentication > Hooks: add the **Customize Access Token (JWT) Claims** hook,
   type Postgres, function `public.ai_app_audience`.
4. MCP `deploy_edge_function`: `supabase/functions/mcp/` as `mcp`, with JWT verification off
   (`verify_jwt = false`); check that the tool takes that option, else deploy with the CLI.
   It reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (else `SUPABASE_ANON_KEY`), which
   Supabase provides, and never a service key.
5. Dashboard: Authentication > URL Configuration: **Site URL** the consent page's workers.dev
   address from step 10, `https://plusplus-consent.<subdomain>.workers.dev` (deploy it first);
   **Redirect URLs** add that address followed by `/oauth/consent**`.
6. Dashboard: Authentication > OAuth Server: on; **Authorization Path** `/oauth/consent`;
   **Allow Dynamic Registration** on. AI apps are then sent to the workers.dev page.
7. Dashboard: Authentication > Sign In / Providers > Email: on.
8. Dashboard: Authentication > Emails > Templates: in **Magic Link** and **Confirm signup**,
   add `{{ .Token }}` so the email carries a code as well as the link.
9. Dashboard: Organization > Team: **Invite** each tester's email. Supabase's built-in email
   sends only to team members, about two emails an hour for the whole project, best effort;
   a code or link lasts an hour, one request a minute.
10. MCP `get_project_url` and `get_publishable_keys`, then
    `SUPABASE_URL=… SUPABASE_PUBLISHABLE_KEY=… node consent/build.ts` and, from `consent/`,
    `npx wrangler deploy` (Cloudflare, signed in as the maintainer). That serves only the
    workers.dev address it prints and leaves plusplus.fit alone; do this before step 5.
    For real use, `npx wrangler deploy --env production` routes
    `https://plusplus.fit/oauth/consent` to the page, and step 5's URLs change to plusplus.fit.
11. MCP `execute_sql`: the made-up seed, once testers have signed in (below).

Apple later: Authentication > Sign In / Providers > Apple with a Services ID and key, then
rebuild with `APPLE_SIGN_IN=true`.

Sign-in keeps the authorization request: every way back (the code, the link, Apple) returns to
the same consent address, `authorization_id` included. The link must open in the browser that
asked for it, so the code is the dependable path.

## Before any real data

On the deployed project, with a token an AI app got:

- Call Supabase's auth API with it: `PUT /auth/v1/user` to change the email, and
  `POST /auth/v1/logout`. Either working means an AI app can act on the account beyond reading.
- Switch the account's access off and time how long the AI app keeps reading (the server checks
  on every call, so it should stop at once), then remove the app's grant and time how long its
  refresh token still works.
- Confirm the Data API accepts a token whose `aud` is the hook's list. Supabase's docs say a
  hook may change `aud` but not what the Data API then requires; the hook keeps
  `authenticated` in the list, and the policies check `client_id`, not the audience.

## Loading made-up training

Once two people have signed in, run the seed for their user ids in the SQL editor or through
`execute_sql`:

```sh
node test/seed.ts <first user id> <second user id> | pbcopy
```

It sets their time zones and switches the AI connection on for both. Access is otherwise set
by hand: `insert into ai_access (owner, allowed) values ('<user id>', true)`.
