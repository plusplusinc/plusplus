# Backend

PlusPlus's server, in Supabase's project layout: one table of records with row-level security,
and an MCP server any AI app can connect to, read only. Nothing here is deployed yet.

- `supabase/migrations/`: the `records` and `ai_access` tables, their rules, and the two
  functions the MCP server calls.
- `supabase/functions/mcp/`: the MCP server, an edge function. `index.ts` is the only Deno file;
  the rest is web-standard `Request` and `Response`, so the tests run it under node.
- `contract/`: the record shapes the app uploads, with one fixture per kind.
- `consent/index.html`: the page Supabase's OAuth server sends a person to, to sign in with
  Apple and allow the AI app. Supabase serves HTML only on a custom domain, so it is meant for
  `https://plusplus.fit/oauth/consent`.
- `test/`: Postgres in memory (PGlite) with a stand-in for Supabase's roles and `auth` schema,
  the made-up seed, and the tests.

```sh
cd backend && npm install && npm test
```

The tests run the migration's rules as Supabase's API runs a request, and the MCP server over
HTTP with the MCP SDK's own client, signed with a key the tests hold. They cannot show that
Supabase's real tokens carry the claims the server checks (`aud`, `client_id`), that Deno runs
the same code, that the Supabase API client's calls reach the functions, or that the consent
page and Sign in with Apple work. Those need a deployed project.

## Settings

The edge function reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (else
`SUPABASE_ANON_KEY`), which Supabase provides, and two optional ones: `MCP_RESOURCE_URL`, the
server's public URL (default `$SUPABASE_URL/functions/v1/mcp`), and `MCP_AUDIENCE`, the `aud` a
token must carry (default `authenticated`). It never uses a service key. The consent page needs
the project's URL and publishable key filled in at deploy.

In the project: asymmetric JWT signing keys (the server checks tokens against the project's
JWKS); Authentication, OAuth Server on, Authorization Path `/oauth/consent`, dynamic client
registration on; Site URL `https://plusplus.fit`; the Apple provider with a Services ID and
key.

## Loading made-up training

Once two people have signed in, copy the seed for their user ids and run it in the SQL editor:

```sh
node test/seed.ts <first user id> <second user id> | pbcopy
```

It also switches the AI connection on for both. Access is otherwise set by hand:
`insert into ai_access (owner, allowed) values ('<user id>', true)`.
