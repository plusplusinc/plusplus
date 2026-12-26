// The contract's fixtures read whole, the seed keeps to their fields, and what a server can't
// read is skipped and counted, never a failed answer.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { getWorkout, history, listWorkouts } from "../supabase/functions/mcp/answers.ts";
import type { RecordRow } from "../supabase/functions/mcp/database.ts";
import { readRows } from "../supabase/functions/mcp/payloads.ts";
import { now } from "./fixture.ts";
import { seedRecords } from "./seed.ts";

const kinds = ["workout", "workoutSession", "exercise", "customization", "equipment", "weekPlan"];
const fixture = (kind: string) =>
  JSON.parse(readFileSync(new URL(`../contract/${kind}.json`, import.meta.url), "utf8")) as Record<string, unknown>;
const row = (kind: string, payload: unknown, format = 1): RecordRow => ({ kind, key: `${kind}-key`, format, payload });

test("every fixture reads with nothing skipped", () => {
  const records = readRows(kinds.filter((kind) => ["workout", "workoutSession", "exercise"].includes(kind))
    .map((kind) => row(kind, fixture(kind))));
  assert.equal(records.unread, 0);
  assert.equal(records.workouts[0].rows.length, 4);
  assert.equal(records.sessions[0].sets.length, 4);
});

test("the seed uses only the fixtures' fields", () => {
  const fields = (value: Record<string, unknown>, nested: string) => [
    ...Object.keys(value),
    ...((value[nested] as Record<string, unknown>[] | undefined) ?? []).flatMap((item) => Object.keys(item).map((key) => `${nested}.${key}`)),
  ];
  for (const record of seedRecords("a", "b")) {
    const nested = record.kind === "workout" ? "rows" : "sets";
    const known = new Set(fields(fixture(record.kind), nested));
    for (const field of fields(record.payload, nested)) {
      assert.ok(known.has(field), `${record.kind} has ${field}, which its fixture doesn't`);
    }
  }
});

test("a newer format, a broken payload, and an unknown unit are skipped and counted", () => {
  const session = fixture("workoutSession");
  const sets = session.sets as Record<string, unknown>[];
  const records = readRows([
    row("workout", fixture("workout"), 2),
    row("workout", "not a document"),
    row("workoutSession", { ...session, sets: [{ ...sets[1], weightUnit: "stone" }, sets[0]] }),
    row("someNewKind", {}),
  ]);
  assert.equal(records.unread, 4);
  assert.equal(records.sessions[0].sets.length, 1);
  assert.match(listWorkouts(records), /4 saved items could not be read/);
  assert.match(history(records, now, "2026-12-15", "2026-12-15"), /^1 workout from Tue, Dec 15, 2026/);
});

test("an unknown side reads as none, and a set with no name takes its exercise's name now", () => {
  const session = fixture("workoutSession");
  const sets = (session.sets as Record<string, unknown>[]).map((set) => ({ ...set, side: "middle" }));
  delete sets[0].exerciseName;
  const records = readRows([row("workout", fixture("workout")), row("workoutSession", { ...session, sets })]);
  assert.equal(records.unread, 0);
  const text = history(records, now, "2026-12-15", "2026-12-15");
  assert.match(text, /- Push-up: 1 × 12 reps/);
  assert.doesNotMatch(text, /each side/);
  assert.match(getWorkout(records, "upper body"), /^Upper body push/);
});

test("with no time zone set or asked for, an answer is in UTC and says so", () => {
  const records = readRows(["workout", "workoutSession"].map((kind) => row(kind, fixture(kind))));
  const text = history(records, now, "2026-12-15", "2026-12-15");
  assert.match(text, /\(UTC\)/);
  assert.ok(text.endsWith("Dates are in UTC: the account has no time zone set yet."), text);
  const zoned = history({ ...records, accountZone: "America/New_York" }, now, "2026-12-15", "2026-12-15");
  assert.match(zoned, /\(America\/New_York\)/);
  assert.doesNotMatch(zoned, /no time zone set/);
});

test("the seed for one person holds only theirs", () => {
  const records = seedRecords("one", "");
  assert.equal(records.length, 21);
  assert.ok(records.every((record) => record.owner === "one"));
});
