// The edge function's entry: settings from the environment, then the shared handler. Only this
// file is Deno's; everything it imports also runs under node in the tests.
import { createRemoteJWKSet } from "jose";
import { supabaseDatabase } from "./database.ts";
import { createServer } from "./server.ts";

const env = (name: string) => Deno.env.get(name) ?? undefined;
const url = env("SUPABASE_URL")!;
// The project's public key: the API needs one on every call, and row-level security, not the
// key, decides what the person's token reads.
const publishableKey = env("SUPABASE_PUBLISHABLE_KEY") ?? env("SUPABASE_ANON_KEY")!;
const issuer = `${url}/auth/v1`;

const serve = createServer({
  resource: env("MCP_RESOURCE_URL") ?? `${url}/functions/v1/mcp`,
  issuer,
  audience: env("MCP_AUDIENCE") ?? "authenticated",
  keys: createRemoteJWKSet(new URL(`${issuer}/.well-known/jwks.json`)),
  database: (token) => supabaseDatabase(url, publishableKey, token),
});

Deno.serve(serve);
