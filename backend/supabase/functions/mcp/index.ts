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
  // The address the access token hook puts in an AI app's tokens; change both together.
  resource: `${url}/functions/v1/mcp`,
  issuer,
  keys: createRemoteJWKSet(new URL(`${issuer}/.well-known/jwks.json`)),
  database: (token) => supabaseDatabase(url, publishableKey, token),
});

Deno.serve(serve);
