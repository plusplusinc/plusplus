// The migration's rules, run in Postgres the way Supabase's API runs a request.
import assert from "node:assert/strict";
import { before, test } from "node:test";
import type { PGlite } from "@electric-sql/pglite";
import { as } from "./db.ts";
import { personA, personB, personC, seededDatabase } from "./fixture.ts";

let db: PGlite;
before(async () => {
  db = await seededDatabase();
});

const app = (sub: string) => ({ role: "authenticated", sub });
const aiApp = (sub: string) => ({ role: "authenticated", sub, client_id: "ai-app-client" });
const signedOut = { role: "anon" };

const owners = async (claims: Record<string, unknown>) =>
  (await as(db, claims, (tx) => tx.query<{ owner: string }>("select distinct owner from public.records"))).rows
    .map((row) => row.owner);

test("a person reads their own records and none of anyone else's", async () => {
  assert.deepEqual(await owners(app(personA)), [personA]);
  assert.deepEqual(await owners(app(personB)), [personB]);
});

test("a person cannot change, delete, or add another person's records", async () => {
  const changed = await as(db, app(personB), (tx) =>
    tx.query("update public.records set format = 9 where owner = $1 returning key", [personA]));
  assert.equal(changed.rows.length, 0);
  const deleted = await as(db, app(personB), (tx) =>
    tx.query("delete from public.records where owner = $1 returning key", [personA]));
  assert.equal(deleted.rows.length, 0);
  await assert.rejects(
    as(db, app(personB), (tx) =>
      tx.query("insert into public.records (owner, kind, key, format, payload) values ($1, 'workout', 'x', 1, '{}')", [personA])),
    /row-level security/,
  );
  const intact = await db.query<{ count: number }>(
    "select count(*)::int as count from public.records where owner = $1 and format = 1",
    [personA],
  );
  assert.ok(intact.rows[0].count > 20);
});

test("a person adds and changes their own records from the app", async () => {
  await as(db, app(personB), async (tx) => {
    await tx.query("insert into public.records (kind, key, format, payload) values ('equipment', 'equipment:x', 1, '{}')");
    const changed = await tx.query("update public.records set deleted_at = now() where key = 'equipment:x' returning key");
    assert.equal(changed.rows.length, 1);
    await tx.query("delete from public.records where key = 'equipment:x'");
  });
});

test("signed out, nothing is readable or callable", async () => {
  for (const sql of [
    "select * from public.records",
    "select * from public.ai_access",
    "select public.ai_connection_allowed()",
    "select * from public.read_records(array['workout'])",
    "insert into public.records (owner, kind, key, format, payload) values (gen_random_uuid(), 'workout', 'x', 1, '{}')",
  ]) {
    await assert.rejects(as(db, signedOut, (tx) => tx.query(sql)), /permission denied/, sql);
  }
});

test("nobody signed in can write an access record, their own included", async () => {
  await assert.rejects(
    as(db, app(personC), (tx) => tx.query("insert into public.ai_access (owner, allowed) values ($1, true)", [personC])),
    /permission denied/,
  );
  await assert.rejects(
    as(db, app(personA), (tx) => tx.query("update public.ai_access set allowed = false")),
    /permission denied/,
  );
});

test("an AI app's token reads only with access on, and never writes", async () => {
  assert.deepEqual(await owners(aiApp(personA)), [personA]);
  assert.deepEqual(await owners(aiApp(personC)), []);
  assert.deepEqual(await owners(app(personC)), [personC]);
  const changed = await as(db, aiApp(personA), (tx) => tx.query("update public.records set format = 9 returning key"));
  assert.equal(changed.rows.length, 0);
  await assert.rejects(
    as(db, aiApp(personA), (tx) =>
      tx.query("insert into public.records (kind, key, format, payload) values ('workout', 'y', 1, '{}')")),
    /row-level security/,
  );
});

test("the server's reads leave out deleted records", async () => {
  const names = await as(db, app(personA), (tx) =>
    tx.query<{ name: string }>("select payload ->> 'name' as name from public.read_records(array['workout'])"));
  assert.ok(!names.rows.some((row) => row.name.startsWith("Old full-body")));
  assert.equal(names.rows.length, 3);
});

test("a payload holding Apple Health's workout id is refused", async () => {
  await assert.rejects(
    as(db, app(personA), (tx) =>
      tx.query(
        "insert into public.records (kind, key, format, payload) values ('workoutSession', 'z', 1, $1)",
        [JSON.stringify({ healthWorkoutID: "0D4E…" })],
      )),
    /check constraint/,
  );
});
