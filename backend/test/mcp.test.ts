// The MCP server over real HTTP, with the SDK's own client, against the seed in PGlite.
import assert from "node:assert/strict";
import { createServer as createHTTPServer, type Server } from "node:http";
import { after, before, test } from "node:test";
import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import { SignJWT } from "jose";
import { createServer } from "../supabase/functions/mcp/server.ts";
import type { PGlite } from "@electric-sql/pglite";
import { pgliteDatabase } from "./db.ts";
import { issuer, now, personA, personB, personC, seededDatabase, signer } from "./fixture.ts";

let http: Server;
let resource: string;
let token: Awaited<ReturnType<typeof signer>>["token"];
let db: PGlite;

before(async () => {
  db = await seededDatabase();
  http = createHTTPServer(async (incoming, outgoing) => {
    const chunks: Buffer[] = [];
    for await (const chunk of incoming) chunks.push(chunk as Buffer);
    const headers = new Headers();
    for (const [name, value] of Object.entries(incoming.headers)) {
      if (typeof value === "string") headers.set(name, value);
    }
    const request = new Request(`http://${incoming.headers.host}${incoming.url}`, {
      method: incoming.method,
      headers,
      body: chunks.length ? Buffer.concat(chunks) : undefined,
    });
    const response = await serve(request);
    outgoing.writeHead(response.status, Object.fromEntries(response.headers));
    outgoing.end(Buffer.from(await response.arrayBuffer()));
  });
  await new Promise<void>((resolve) => http.listen(0, "127.0.0.1", resolve));
  const { port } = http.address() as { port: number };
  resource = `http://127.0.0.1:${port}/functions/v1/mcp`;
  const keys = await signer(resource);
  token = keys.token;
  const serve = createServer({
    resource,
    issuer,
    keys: keys.keys,
    database: (_token, claims) => pgliteDatabase(db, claims),
    now: () => now,
  });
});

after(async () => {
  await new Promise<void>((resolve) => http.close(() => resolve()));
  await db.close();
});

const initialize = (bearer?: string) =>
  fetch(resource, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json, text/event-stream",
      ...(bearer ? { Authorization: `Bearer ${bearer}` } : {}),
    },
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1" } },
    }),
  });

async function connect(sub: string) {
  const client = new Client({ name: "plusplus-test", version: "1.0.0" });
  const bearer = await token(sub);
  await client.connect(new StreamableHTTPClientTransport(new URL(resource), {
    requestInit: { headers: { Authorization: `Bearer ${bearer}` } },
  }));
  return client;
}

async function call(client: Client, name: string, args: Record<string, unknown> = {}) {
  const result = await client.callTool({ name, arguments: args });
  const content = result.content as { type: string; text: string }[];
  return content.map((block) => block.text).join("\n");
}

test("the protected resource metadata names the resource and Supabase Auth", async () => {
  const response = await fetch(`${resource}/oauth-protected-resource`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    resource,
    authorization_servers: [issuer],
    bearer_methods_supported: ["header"],
    scopes_supported: ["openid"],
    resource_name: "PlusPlus",
  });
});

test("no token: 401, with a challenge naming the least scope and pointing at the metadata", async () => {
  const response = await initialize();
  assert.equal(response.status, 401);
  assert.equal(
    response.headers.get("WWW-Authenticate"),
    `Bearer scope="openid", resource_metadata="${resource}/oauth-protected-resource"`,
  );
});

test("a token whose approval was removed: 401, so the app signs in again", async () => {
  const response = await initialize(await token(personA, { session_id: "5e000000-0000-4000-8000-0000000000ff" }));
  assert.equal(response.status, 401);
  assert.match(response.headers.get("WWW-Authenticate") ?? "", /error_description="The approval for this app was removed\."/);
});

for (const [name, changes, detail] of [
  ["an expired token", { exp: Math.floor(now.getTime() / 1000) - 10 }, "The token has expired."],
  [
    "a token for another server",
    { aud: ["authenticated", "https://some-other-server.example/mcp"] },
    "The token is not for this server.",
  ],
  ["an AI app's token without the hook's audience", { aud: "authenticated" }, "The token is not for this server."],
  [
    "the app's own sign-in token",
    { aud: "authenticated", client_id: undefined },
    "The token is not for this server.",
  ],
  ["a token for this server with no client_id", { client_id: undefined }, "The token was not issued to an AI app."],
  ["a token from another issuer", { iss: "https://elsewhere.supabase.co/auth/v1" }, "The token is not valid."],
] as const) {
  test(`${name}: 401 invalid_token`, async () => {
    const response = await initialize(await token(personA, changes));
    assert.equal(response.status, 401);
    const challenge = response.headers.get("WWW-Authenticate") ?? "";
    assert.match(challenge, /^Bearer error="invalid_token"/);
    assert.ok(challenge.includes(`error_description="${detail}"`), challenge);
    assert.ok(challenge.includes(`resource_metadata="${resource}/oauth-protected-resource"`));
  });
}

test("a token signed by another key: 401 invalid_token", async () => {
  const other = await signer(resource);
  const response = await initialize(await other.token(personA));
  assert.equal(response.status, 401);
  assert.match(response.headers.get("WWW-Authenticate") ?? "", /error="invalid_token"/);
});

test("signing keys that can't be fetched: 503, not a sign-in challenge", async () => {
  const serve = createServer({
    resource,
    issuer,
    keys: () => Promise.reject(new TypeError("fetch failed")),
    database: () => assert.fail("no database call without a checked token"),
    now: () => now,
  });
  const response = await serve(new Request(resource, {
    method: "POST",
    headers: { Authorization: `Bearer ${await token(personA)}`, "Content-Type": "application/json" },
    body: "{}",
  }));
  assert.equal(response.status, 503);
  assert.equal(response.headers.get("WWW-Authenticate"), null);
});

test("a token signed with a shared secret (HS256): 401 invalid_token", async () => {
  const secret = new TextEncoder().encode("a shared secret of at least thirty-two bytes");
  const forged = await new SignJWT({ role: "authenticated", client_id: "x", aud: ["authenticated", resource], iss: issuer })
    .setProtectedHeader({ alg: "HS256", kid: "test" })
    .setSubject(personA)
    .setExpirationTime(Math.floor(now.getTime() / 1000) + 3600)
    .sign(secret);
  const response = await initialize(forged);
  assert.equal(response.status, 401);
});

test("the caller's time zone wins over the account's", async () => {
  const client = await connect(personA);
  const text = await call(client, "workout_history", { from: "2026-12-21", to: "2026-12-21", timeZone: "Asia/Tokyo" });
  assert.ok(text.startsWith("1 workout from Mon, Dec 21, 2026 to Mon, Dec 21, 2026 (Asia/Tokyo)"), text);
  assert.ok(text.includes("Mon, Dec 21, 2026, 8:00 PM"), text);
  await client.close();
});

test("no access record: 403, and no challenge to sign in again", async () => {
  const response = await initialize(await token(personC));
  assert.equal(response.status, 403);
  assert.equal(response.headers.get("WWW-Authenticate"), null);
  const body = await response.json();
  assert.match(body.error.message, /AI connection is not switched on/);
});

test("a 2025-era client's initialize is answered too", async () => {
  const response = await initialize(await token(personA));
  assert.equal(response.status, 200);
  const text = await response.text();
  assert.match(text, /"serverInfo":\{"name":"plusplus"/);
});

test("the client sees four read-only tools", async () => {
  const client = await connect(personA);
  const { tools } = await client.listTools();
  assert.deepEqual(tools.map((tool) => tool.name).sort(), [
    "exercise_history",
    "get_workout",
    "list_workouts",
    "workout_history",
  ]);
  assert.ok(tools.every((tool) => tool.annotations?.readOnlyHint === true));
  await client.close();
});

test("list_workouts: the person's three, latest first, with counts and last dates", async () => {
  const client = await connect(personA);
  const text = await call(client, "list_workouts");
  assert.equal(
    text,
    [
      "3 saved workouts (dates in America/New_York):",
      "- Upper body push with the long warm-up I do before work: 6 exercises, 2 of them in supersets. Done 6 times, last on Mon, Dec 21, 2026.",
      "- Legs and core for the days I only have twenty minutes: 3 exercises. Done 5 times, last on Fri, Dec 18, 2026.",
      "- Pull day, plus the hanging stuff my shoulders keep asking for: 6 exercises, 2 of them in supersets. Done 5 times, last on Wed, Dec 16, 2026.",
    ].join("\n"),
  );
  await client.close();
});

test("get_workout: rows in order, the superset grouped, by part of the name", async () => {
  const client = await connect(personA);
  const text = await call(client, "get_workout", { workout: "upper body push" });
  assert.equal(
    text,
    [
      "Upper body push with the long warm-up I do before work",
      "1. Forward arm circles: 1 × 30 s",
      "2. Push-up: 3 × 12 reps, rest 1 min",
      "3. Dumbbell bench press: 3 × 8 reps at 50 lb",
      "4. Superset of 2, rest 1 min 30 s after each round:",
      "   a. Overhead press: 3 × 10 reps at 30 lb",
      "   b. Lateral raise: 3 × 12 reps at 15 lb",
      "5. Plank: 3 × 45 s, rest 30 s",
      "Last done Mon, Dec 21, 2026; done 6 times in all.",
      "A rest not shown follows the reps or time, as the app sets it.",
    ].join("\n"),
  );
  await client.close();
});

test("workout_history: the last seven days by default, sets as done", async () => {
  const client = await connect(personA);
  const text = await call(client, "workout_history");
  assert.ok(text.startsWith("3 workouts from Wed, Dec 16, 2026 to Tue, Dec 22, 2026 (America/New_York):"), text);
  assert.ok(text.includes("Wed, Dec 16, 2026, 6:07 AM"), text);
  assert.ok(text.includes("- Dumbbell row: 3 × 8 reps at 65 lb"), text);
  assert.ok(text.includes("- Towel row on the backyard tree: 2 × 10 reps each side"), text);
  assert.ok(text.includes("- Goblet squat: 10, 10, 8 reps at 50 lb, planned 3 × 10 reps at 50 lb"), text);
  assert.ok(text.includes("- Dumbbell bench press: 3 × 8 reps at 60 lb"), text);
  assert.ok(text.includes("Mon, Dec 21, 2026, 6:00 AM, 33 min: Upper body push"), text);
  assert.ok(text.includes("- Side plank: 2 × 30 s each side"), text);
  assert.ok(text.includes("- Plank: 3 × 45 s"), text);
  await client.close();
});

test("workout_history: an explicit range, and a bad date answered as an error", async () => {
  const client = await connect(personA);
  const text = await call(client, "workout_history", { from: "2026-11-16", to: "2026-11-22" });
  assert.ok(text.startsWith("3 workouts from Mon, Nov 16, 2026 to Sun, Nov 22, 2026"), text);
  for (const day of ["last week", "2026-02-30", "2026-13-45", "9999-12-31"]) {
    const result = await client.callTool({ name: "workout_history", arguments: { from: "2026-01-01", to: day } });
    assert.equal(result.isError, true, day);
  }
  await client.close();
});

test("exercise_history: a range without it names the range, not never", async () => {
  const client = await connect(personA);
  const text = await call(client, "exercise_history", { exercise: "dumbbell row", from: "2026-12-22", to: "2026-12-22" });
  assert.equal(text.split("\n")[0], `No logged sets of "dumbbell row" from Tue, Dec 22, 2026 to Tue, Dec 22, 2026.`);
  await client.close();
});

test("exercise_history: every time it was done, and the best set", async () => {
  const client = await connect(personA);
  const text = await call(client, "exercise_history", { exercise: "dumbbell row" });
  assert.equal(
    text,
    [
      "Dumbbell row: 5 workouts (America/New_York).",
      "- Wed, Nov 18, 2026: 3 × 8 reps at 55 lb",
      "- Wed, Nov 25, 2026: 3 × 8 reps at 55 lb",
      "- Wed, Dec 2, 2026: 3 × 8 reps at 60 lb",
      "- Wed, Dec 9, 2026: 3 × 8 reps at 60 lb",
      "- Wed, Dec 16, 2026: 3 × 8 reps at 65 lb",
      "Best set: 8 reps at 65 lb, on Wed, Dec 16, 2026.",
    ].join("\n"),
  );
  await client.close();
});

test("the second person sees only their own, in their own zone and units", async () => {
  const client = await connect(personB);
  const list = await call(client, "list_workouts");
  assert.ok(list.startsWith("2 saved workouts (dates in America/Los_Angeles):"), list);
  assert.ok(!list.includes("Upper body push"), list);
  const rows = await call(client, "exercise_history", { exercise: "one-arm row" });
  assert.ok(rows.startsWith("One-arm row on the bench: 5 workouts"), rows);
  assert.ok(rows.includes("3 × 10 reps at 10 kg each side"), rows);
  const theirs = await call(client, "exercise_history", { exercise: "dumbbell bench press" });
  assert.match(theirs, /^No logged sets of "dumbbell bench press"/);
  await client.close();
});
