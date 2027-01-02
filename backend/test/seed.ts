// Made-up training for one or two people, in contract/README.md's shapes: several weeks each,
// long sentence-like workout names, supersets, timed and per-side sets, a created exercise, and a
// renamed built-in. Run as a script to print the SQL that loads it into a real project:
//   node test/seed.ts <first person's user id> [<second person's user id>]
import { createHash } from "node:crypto";

export interface SeedRecord {
  owner: string;
  kind: string;
  key: string;
  format: number;
  payload: Record<string, unknown>;
  deletedAt?: string;
}

/** A UUID made from `name`, upper case as Swift writes one, so the seed is the same every run. */
export function uuid(name: string): string {
  const hex = createHash("sha256").update(name).digest("hex");
  const variant = ((parseInt(hex[16], 16) & 0x3) | 0x8).toString(16);
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-4${hex.slice(13, 16)}-${variant}${hex.slice(17, 20)}-${hex.slice(20, 32)}`
    .toUpperCase();
}

interface Row {
  exerciseID: string;
  exerciseName: string;
  sets: number;
  reps?: number;
  seconds?: number;
  weight?: number;
  /** Added to the weight every two weeks. */
  step?: number;
  perSide?: boolean;
  superset?: string;
  roundRest?: number;
  rest?: number;
}

interface Plan {
  name: string;
  rows: Row[];
}

interface Person {
  owner: string;
  tag: string;
  unit: "lb" | "kg";
  timeZone: string;
  /** UTC hour of the usual start. */
  startHour: number;
  plans: Plan[];
  /** Days from 2026-11-16 (a Monday) each session falls on, cycling through the plans. */
  days: number[];
}

const towelRow = "created:5e0a1c2b-3d4f-4a6b-8c9d-0e1f2a3b4c5d";

/** The two people, or the first alone when `second` is empty. */
function people(first: string, second: string): Person[] {
  return ([
    {
      owner: first,
      tag: "a",
      unit: "lb",
      timeZone: "America/New_York",
      startHour: 11,
      days: [0, 2, 4, 7, 9, 11, 14, 16, 18, 21, 23, 25, 28, 30, 32, 35],
      plans: [
        {
          name: "Upper body push with the long warm-up I do before work",
          rows: [
            { exerciseID: "forward-arm-circles", exerciseName: "Forward arm circles", sets: 1, seconds: 30 },
            { exerciseID: "push-up", exerciseName: "Push-up", sets: 3, reps: 12, rest: 60 },
            { exerciseID: "dumbbell-bench-press", exerciseName: "Dumbbell bench press", sets: 3, reps: 8, weight: 50, step: 5 },
            { exerciseID: "overhead-press", exerciseName: "Overhead press", sets: 3, reps: 10, weight: 30, superset: "press", roundRest: 90 },
            { exerciseID: "lateral-raise", exerciseName: "Lateral raise", sets: 3, reps: 12, weight: 15, superset: "press", roundRest: 90 },
            { exerciseID: "plank", exerciseName: "Plank", sets: 3, seconds: 45, rest: 30 },
          ],
        },
        {
          name: "Pull day, plus the hanging stuff my shoulders keep asking for",
          rows: [
            { exerciseID: "pull-up", exerciseName: "Pull-up", sets: 4, reps: 6 },
            { exerciseID: "dumbbell-row", exerciseName: "Dumbbell row", sets: 3, reps: 8, weight: 55, step: 5 },
            { exerciseID: towelRow, exerciseName: "Towel row on the backyard tree", sets: 2, reps: 10, perSide: true },
            { exerciseID: "face-pull", exerciseName: "Face pull", sets: 3, reps: 15, superset: "rear", roundRest: 60 },
            { exerciseID: "band-pull-apart", exerciseName: "Band pull-apart", sets: 3, reps: 20, superset: "rear", roundRest: 60 },
            { exerciseID: "dead-hang", exerciseName: "Dead hang", sets: 3, seconds: 40 },
          ],
        },
        {
          name: "Legs and core for the days I only have twenty minutes",
          rows: [
            { exerciseID: "goblet-squat", exerciseName: "Goblet squat", sets: 3, reps: 10, weight: 40, step: 5 },
            { exerciseID: "bulgarian-split-squat", exerciseName: "Bulgarian split squat", sets: 2, reps: 8, weight: 25, perSide: true },
            { exerciseID: "side-plank", exerciseName: "Side plank", sets: 2, seconds: 30, perSide: true },
          ],
        },
      ],
    },
    {
      owner: second,
      tag: "b",
      unit: "kg",
      timeZone: "America/Los_Angeles",
      startHour: 15,
      days: [15, 17, 19, 22, 24, 26, 29, 31, 33],
      plans: [
        {
          name: "Morning strength before everyone else in the house wakes up",
          rows: [
            { exerciseID: "kettlebell-swing", exerciseName: "Kettlebell swing", sets: 4, reps: 15, weight: 12, step: 4 },
            { exerciseID: "dumbbell-row", exerciseName: "One-arm row on the bench", sets: 3, reps: 10, weight: 10, perSide: true },
            { exerciseID: "glute-bridge", exerciseName: "Glute bridge", sets: 3, reps: 12, superset: "floor", roundRest: 45 },
            { exerciseID: "dead-bug", exerciseName: "Dead bug", sets: 3, reps: 10, superset: "floor", roundRest: 45 },
          ],
        },
        {
          name: "Easy stretching for the evenings my back is stiff",
          rows: [
            { exerciseID: "cat-cow", exerciseName: "Cat-cow", sets: 2, seconds: 45 },
            { exerciseID: "pigeon-stretch", exerciseName: "Pigeon stretch", sets: 2, seconds: 60, perSide: true },
          ],
        },
      ],
    },
  ] as Person[]).filter((person) => person.owner);
}

const start = Date.UTC(2026, 10, 16);
const iso = (time: number) => new Date(time).toISOString();

function workoutPayload(person: Person, plan: Plan) {
  return {
    editedAt: iso(start - 86_400_000),
    name: plan.name,
    rows: plan.rows.map((row) => {
      const fields: Record<string, unknown> = {
        exerciseID: row.exerciseID,
        exerciseName: row.exerciseName,
        id: uuid(`${person.tag}:${plan.name}:${row.exerciseID}`),
        isRestAuto: row.rest === undefined,
        isRoundRestAuto: row.roundRest === undefined,
        sets: row.sets,
      };
      if (row.reps !== undefined) fields.reps = row.reps;
      if (row.seconds !== undefined) fields.seconds = row.seconds;
      if (row.weight !== undefined) Object.assign(fields, { weight: row.weight, weightUnit: person.unit });
      if (row.rest !== undefined) fields.rest = row.rest;
      if (row.superset) fields.supersetID = uuid(`${person.tag}:${plan.name}:${row.superset}`);
      if (row.roundRest !== undefined) fields.roundRest = row.roundRest;
      return fields;
    }),
  };
}

function sessionPayload(person: Person, plan: Plan, day: number, index: number) {
  const startedAt = start + day * 86_400_000 + person.startHour * 3_600_000 + (index % 3) * 420_000;
  let clock = 0;
  const sets: Record<string, unknown>[] = [];
  const weightOn = (row: Row) =>
    row.weight === undefined ? undefined : row.weight + (row.step ?? 0) * Math.floor(day / 14);
  // Supersets go round by round through their members; plain rows set by set.
  const groups: Row[][] = [];
  for (const row of plan.rows) {
    const last = groups.at(-1);
    if (row.superset && last?.[0].superset === row.superset) last.push(row);
    else groups.push([row]);
  }
  for (const group of groups) {
    const rounds = Math.max(...group.map((row) => row.sets));
    for (let round = 1; round <= rounds; round += 1) {
      for (const row of group) {
        if (round > row.sets) continue;
        for (const side of row.perSide ? ["left", "right"] : [undefined]) {
          clock += row.seconds ?? 60;
          const weight = weightOn(row);
          // Every third time, the last set of the first loaded row falls two reps short.
          const short = row === plan.rows.find((one) => one.weight !== undefined) && round === row.sets && index % 3 === 2;
          const set: Record<string, unknown> = {
            clockWhenLogged: clock,
            exerciseID: row.exerciseID,
            exerciseName: row.exerciseName,
            id: uuid(`${person.tag}:${day}:${row.exerciseID}:${round}:${side}`),
            loggedAt: iso(startedAt + clock * 1000),
            restAdjustment: 0,
            round,
            rowID: uuid(`${person.tag}:${plan.name}:${row.exerciseID}`),
            timeAdded: 0,
          };
          if (row.reps !== undefined) Object.assign(set, { plannedReps: row.reps, reps: short ? row.reps - 2 : row.reps });
          if (row.seconds !== undefined) Object.assign(set, { plannedSeconds: row.seconds, seconds: row.seconds });
          if (weight !== undefined) {
            Object.assign(set, { plannedWeight: weight, plannedWeightUnit: person.unit, weight, weightUnit: person.unit });
          }
          if (side) set.side = side;
          sets.push(set);
          clock += row.roundRest ?? row.rest ?? 75;
        }
      }
    }
  }
  return {
    activity: "traditionalStrength",
    endedAt: iso(startedAt + clock * 1000),
    pausedSeconds: 0,
    sets,
    startedAt: iso(startedAt),
    workoutID: uuid(`${person.tag}:${plan.name}`),
    workoutName: plan.name,
  };
}

export function seedRecords(first: string, second: string): SeedRecord[] {
  const records: SeedRecord[] = [];
  for (const person of people(first, second)) {
    for (const plan of person.plans) {
      records.push({
        owner: person.owner,
        kind: "workout",
        key: uuid(`${person.tag}:${plan.name}`),
        format: 1,
        payload: workoutPayload(person, plan),
      });
    }
    person.days.forEach((day, index) => {
      const plan = person.plans[index % person.plans.length];
      records.push({
        owner: person.owner,
        kind: "workoutSession",
        key: uuid(`${person.tag}:session:${day}`),
        format: 1,
        payload: sessionPayload(person, plan, day, index),
      });
    });
  }
  records.push(
    {
      owner: first,
      kind: "exercise",
      key: towelRow,
      format: 1,
      payload: {
        createdAt: "2026-11-02T14:00:00.000Z",
        equipment: "",
        id: towelRow,
        isPerSide: true,
        kind: "strength",
        measure: "reps",
        muscleGroups: "back,arms",
        name: "Towel row on the backyard tree",
        note: "Feet closer to the trunk makes it harder.",
      },
    },
    {
      owner: second,
      kind: "customization",
      key: "dumbbell-row",
      format: 1,
      payload: {
        changed: "name",
        editedAt: "2026-11-20T18:30:00.000Z",
        equipment: "dumbbells,bench",
        exerciseID: "dumbbell-row",
        isPerSide: true,
        kind: "strength",
        measure: "reps",
        muscleGroups: "back",
        name: "One-arm row on the bench",
        note: "",
      },
    },
    // A workout the first person deleted: kept, and never shown.
    {
      owner: first,
      kind: "workout",
      key: uuid("a:deleted"),
      format: 1,
      payload: { editedAt: "2026-11-10T12:00:00.000Z", name: "Old full-body circuit I stopped doing", rows: [] },
      deletedAt: "2026-11-15T12:00:00.000Z",
    },
  );
  return records.filter((record) => record.owner);
}

/** Each person's `account_settings` row: the time zone the app would set. */
export function seedTimeZones(first: string, second: string): { owner: string; timeZone: string }[] {
  return people(first, second).map((person) => ({ owner: person.owner, timeZone: person.timeZone }));
}

const quote = (value: string) => `'${value.replace(/'/g, "''")}'`;

export function seedSQL(first: string, second: string): string {
  const values = seedRecords(first, second).map((record) =>
    `(${quote(record.owner)}, ${quote(record.kind)}, ${quote(record.key)}, ${record.format}, ` +
    `${quote(JSON.stringify(record.payload))}::jsonb, ${record.deletedAt ? quote(record.deletedAt) : "null"})`
  );
  return `insert into public.records (owner, kind, key, format, payload, deleted_at) values\n` +
    `${values.join(",\n")};\n` +
    `insert into public.account_settings (owner, time_zone) values ${
      seedTimeZones(first, second).map((one) => `(${quote(one.owner)}, ${quote(one.timeZone)})`).join(", ")
    };\n` +
    `insert into public.ai_access (owner, allowed) values ${
      people(first, second).map((person) => `(${quote(person.owner)}, true)`).join(", ")
    };\n`;
}

if (import.meta.main) {
  const ids = process.argv.slice(2);
  if (ids.length < 1 || ids.length > 2) {
    console.error("usage: node test/seed.ts <first person's user id> [<second person's user id>]");
    process.exit(64);
  }
  process.stdout.write(seedSQL(ids[0], ids[1] ?? ""));
}
