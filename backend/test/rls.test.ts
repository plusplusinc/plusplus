// The migration's rules, run in Postgres the way Supabase's API runs a request. `npm test` runs
// this file twice: with no default grants, and with Supabase's grant-everything defaults.
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import type { PGlite } from "@electric-sql/pglite";
import { as, pgliteDatabase, withSupabaseDefaults } from "./db.ts";
import { aiAppClaims, personA, personB, personC, seededDatabase, sessionOf } from "./fixture.ts";

let db: PGlite;
before(async () => {
  db = await seededDatabase();
});
after(() => db.close());

const app = (sub: string) => ({ role: "authenticated", sub });
const aiApp = aiAppClaims;
const signedOut = { role: "anon" };

const owners = async (claims: Record<string, unknown>, table = "records") =>
  (await as(db, claims, (tx) => tx.query<{ owner: string }>(`select distinct owner from public.${table}`))).rows
    .map((row) => row.owner);

test(`grants: ${withSupabaseDefaults ? "Supabase's defaults on" : "no defaults"}`, () => {});

test("a person reads their own records and settings, and none of anyone else's", async () => {
  assert.deepEqual(await owners(app(personA)), [personA]);
  assert.deepEqual(await owners(app(personB)), [personB]);
  assert.deepEqual(await owners(app(personA), "account_settings"), [personA]);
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
  await assert.rejects(
    as(db, app(personB), (tx) =>
      tx.query("insert into public.account_settings (owner, time_zone) values ($1, 'UTC')", [personA])),
    /row-level security|duplicate key/,
  );
});

test("the app adds, changes, and deletes its own records, and upserts its time zone", async () => {
  await as(db, app(personB), async (tx) => {
    await tx.query("insert into public.records (kind, key, format, payload) values ('equipment', 'equipment:x', 1, '{}')");
    const changed = await tx.query("update public.records set deleted_at = now() where key = 'equipment:x' returning key");
    assert.equal(changed.rows.length, 1);
    await tx.query("delete from public.records where key = 'equipment:x'");
    // What the API's upsert sends: the owner comes from the token.
    await tx.query(
      "insert into public.account_settings (time_zone) values ('Europe/Paris') on conflict (owner) do update set time_zone = excluded.time_zone",
    );
    const zone = await tx.query<{ zone: string }>("select public.account_time_zone() as zone");
    assert.equal(zone.rows[0].zone, "Europe/Paris");
    throw new Error("roll back");
  }).catch((error) => assert.equal(error.message, "roll back"));
});

test("signed out, nothing is readable or callable", async () => {
  for (const sql of [
    "select * from public.records",
    "select * from public.ai_access",
    "select * from public.account_settings",
    "select public.ai_connection_allowed()",
    "select public.account_time_zone()",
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
  assert.deepEqual(await owners(aiApp(personA), "account_settings"), [personA]);
  assert.deepEqual(await owners(aiApp(personC)), []);
  assert.deepEqual(await owners(app(personC)), [personC]);
  for (const sql of [
    "update public.records set format = 9 returning key",
    "delete from public.records returning key",
    "update public.account_settings set time_zone = 'UTC' returning owner",
  ]) {
    const result = await as(db, aiApp(personA), (tx) => tx.query(sql));
    assert.equal(result.rows.length, 0, sql);
  }
  await assert.rejects(
    as(db, aiApp(personA), (tx) =>
      tx.query("insert into public.records (kind, key, format, payload) values ('workout', 'y', 1, '{}')")),
    /row-level security/,
  );
});

test("reading the tables directly, an AI app sees no deleted record and only the kinds it was told of", async () => {
  const seen = async (claims: Record<string, unknown>) =>
    (await as(db, claims, (tx) =>
      tx.query<{ kind: string; deleted: boolean }>(
        "select distinct kind, deleted_at is not null as deleted from public.records order by kind",
      ))).rows;
  assert.deepEqual(await seen(aiApp(personA)), [
    { kind: "exercise", deleted: false },
    { kind: "workout", deleted: false },
    { kind: "workoutSession", deleted: false },
  ]);
  assert.ok((await seen(app(personA))).some((row) => row.deleted), "the app's own sign-in still sees its deletes");
  assert.ok(!(await seen(aiApp(personB))).some((row) => row.kind === "customization"));
  assert.ok((await seen(app(personB))).some((row) => row.kind === "customization"));
});

test("an AI app's token reads nothing once its approval is removed, at once", async () => {
  const state = async (claims: Record<string, unknown>) =>
    (await as(db, claims, (tx) => tx.query<{ state: string }>("select public.ai_access_state() as state"))).rows[0].state;
  assert.equal(await state(aiApp(personA)), "on");
  assert.equal(await state(aiApp(personC)), "off");
  // Removing the approval deletes the app's session; the token itself is still unexpired.
  await db.transaction(async (tx) => {
    await tx.query("delete from auth.sessions where id = $1", [sessionOf(personA)]);
    for (const table of ["records", "ai_access", "account_settings"]) {
      await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(aiApp(personA))]);
      await tx.exec("set local role authenticated");
      const rows = await tx.query(`select 1 from public.${table}`);
      assert.equal(rows.rows.length, 0, table);
      await tx.exec("reset role");
    }
    await tx.exec("set local role authenticated");
    assert.equal((await tx.query<{ s: string }>("select public.ai_access_state() as s")).rows[0].s, "revoked");
    await tx.exec("reset role");
    // The app's own sign-in still reads.
    await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(app(personA))]);
    await tx.exec("set local role authenticated");
    assert.ok((await tx.query("select 1 from public.records")).rows.length > 0);
    await tx.exec("reset role");
    await tx.rollback();
  });
  // A token with no session, another person's session, another app's, or a session past its
  // time limit reads nothing.
  for (const claims of [
    { ...aiApp(personA), session_id: undefined },
    { ...aiApp(personA), session_id: sessionOf(personB) },
    { ...aiApp(personA), client_id: "c2000000-0000-4000-8000-0000000000c2" },
  ]) {
    assert.deepEqual(await owners(claims), [], JSON.stringify(claims));
    assert.equal(await state(claims), "revoked");
  }
  await db.transaction(async (tx) => {
    await tx.query("update auth.sessions set not_after = now() - interval '1 minute' where id = $1", [sessionOf(personA)]);
    await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(aiApp(personA))]);
    await tx.exec("set local role authenticated");
    assert.equal((await tx.query("select 1 from public.records")).rows.length, 0);
    await tx.exec("reset role");
    await tx.rollback();
  });
});

test("if Supabase Auth's sessions table can't be read, an AI app's read fails rather than opens", async () => {
  await db.transaction(async (tx) => {
    await tx.exec("alter table auth.sessions rename column oauth_client_id to client");
    await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(aiApp(personA))]);
    await tx.exec("set local role authenticated");
    await assert.rejects(tx.query("select 1 from public.records"), /oauth_client_id/);
    await tx.rollback();
  }).catch((error) => {
    if (!/rolled back|aborted/i.test(String(error))) throw error;
  });
});

test("every public table has row-level security and the four AI app policies", async () => {
  const tables = await db.query<{ name: string; secured: boolean }>(
    "select c.relname as name, c.relrowsecurity as secured from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind = 'r'",
  );
  assert.ok(tables.rows.length >= 3);
  for (const table of tables.rows) {
    assert.ok(table.secured, `${table.name} has no row-level security`);
    const policies = await db.query<{ cmd: string }>(
      "select cmd from pg_policies where schemaname = 'public' and tablename = $1 and permissive = 'RESTRICTIVE' and coalesce(qual, '') || coalesce(with_check, '') like '%is_ai_app%'",
      [table.name],
    );
    assert.deepEqual(policies.rows.map((row) => row.cmd).sort(), ["DELETE", "INSERT", "SELECT", "UPDATE"], table.name);
    const read = await db.query(
      "select 1 from pg_policies where schemaname = 'public' and tablename = $1 and permissive = 'RESTRICTIVE' and cmd = 'SELECT' and qual like '%ai_access_state%'",
      [table.name],
    );
    assert.equal(read.rows.length, 1, `${table.name}'s AI app read policy doesn't check the session`);
  }
});

test("the server's reads leave out deleted records", async () => {
  const names = await as(db, app(personA), (tx) =>
    tx.query<{ name: string }>("select payload ->> 'name' as name from public.read_records(array['workout'])"));
  assert.ok(!names.rows.some((row) => row.name.startsWith("Old full-body")));
  assert.equal(names.rows.length, 3);
});

test("a payload holding Apple Health's workout id, at any depth, is refused", async () => {
  for (const payload of [{ healthWorkoutID: "x" }, { sets: [{ round: 1, healthWorkoutID: "x" }] }]) {
    await assert.rejects(
      as(db, app(personA), (tx) =>
        tx.query("insert into public.records (kind, key, format, payload) values ('workoutSession', 'z', 1, $1)", [
          JSON.stringify(payload),
        ])),
      /no_health_ids/,
    );
  }
});

test("a key over 200 characters and a payload over 256 kB are refused", async () => {
  await assert.rejects(
    as(db, app(personA), (tx) =>
      tx.query("insert into public.records (kind, key, format, payload) values ('workout', $1, 1, '{}')", ["k".repeat(201)])),
    /check constraint/,
  );
  await assert.rejects(
    as(db, app(personA), (tx) =>
      tx.query("insert into public.records (kind, key, format, payload) values ('workout', 'big', 1, $1)", [
        JSON.stringify({ name: "x".repeat(262_144) }),
      ])),
    /payload_size/,
  );
});

test("an account at its cap can't add a record but can still edit and delete", async () => {
  const held = await as(db, app(personA), (tx) => tx.query<{ n: number }>("select count(*)::int as n from public.records"));
  const cap = held.rows[0].n;
  await db.exec(`create or replace function public.records_cap() returns integer language sql immutable set search_path = '' as $$ select ${cap} $$`);
  const upsert = (key: string, deleted = false) =>
    as(db, app(personA), (tx) =>
      tx.query(
        `insert into public.records (kind, key, format, payload, deleted_at) values ('workout', $1, 1, '{"name":"x"}', $2)
         on conflict (owner, kind, key) do update set payload = excluded.payload, deleted_at = excluded.deleted_at`,
        [key, deleted ? new Date().toISOString() : null],
      ));
  try {
    const existing = (await as(db, app(personA), (tx) =>
      tx.query<{ key: string }>("select key from public.records where kind = 'workout' limit 1"))).rows[0].key;
    await upsert(existing);
    await upsert(existing, true);
    await assert.rejects(upsert("one-more"), new RegExp(`would hold more than ${cap} records, the most PlusPlus keeps`));
  } finally {
    await db.exec("create or replace function public.records_cap() returns integer language sql immutable set search_path = '' as $$ select 50000 $$");
  }
});

test("past 1,000 sessions, the server's reads page through every one, oldest first", async () => {
  const fresh = await seededDatabase();
  await fresh.query(
    `insert into public.records (owner, kind, key, format, payload)
     select $1, 'workoutSession', 'many-' || n, 1,
       jsonb_build_object('startedAt', to_char(timestamptz '2020-01-01' + n * interval '1 day', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'sets', '[]'::jsonb)
     from generate_series(1, 1200) n`,
    [personB],
  );
  // Hosted Supabase caps a response at 1,000 rows; a cap of 300 makes several short pages.
  const database = pgliteDatabase(fresh, aiApp(personB), 300);
  const all = await database.readRecords(["workoutSession"]);
  assert.equal(all.length, 1200 + 9);
  const starts = all.map((row) => (row.payload as { startedAt: string }).startedAt);
  assert.deepEqual(starts, [...starts].sort());
  const ranged = await database.readRecords(["workoutSession"], {
    from: new Date("2021-01-01T00:00:00Z"),
    before: new Date("2021-02-01T00:00:00Z"),
  });
  assert.equal(ranged.length, 31);
  await fresh.close();
});

test("the access token hook adds the MCP server to an AI app's token only", async () => {
  const run = async (claims: Record<string, unknown>) => {
    const result = await db.transaction(async (tx) => {
      await tx.exec("set local role supabase_auth_admin");
      return tx.query<{ claims: Record<string, unknown> }>(
        "select public.ai_app_audience($1) -> 'claims' as claims",
        [JSON.stringify({ user_id: personA, claims, authentication_method: "oauth" })],
      );
    });
    return result.rows[0].claims;
  };
  const iss = "https://ref.supabase.co/auth/v1";
  assert.deepEqual((await run({ iss, aud: "authenticated", client_id: "c" })).aud, [
    "authenticated",
    "https://ref.supabase.co/functions/v1/mcp",
  ]);
  assert.equal((await run({ iss, aud: "authenticated" })).aud, "authenticated");
  await assert.rejects(
    as(db, app(personA), (tx) => tx.query("select public.ai_app_audience('{}')")),
    /permission denied/,
  );
});
