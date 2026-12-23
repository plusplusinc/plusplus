// Reading records into what the answers need, from the documents contract/README.md describes.
// A record in a format this server doesn't know, or that doesn't fit its format, reads as
// nothing; a set it can't read is left out; both are counted, so an answer can say so.
import type { RecordRow } from "./database.ts";

export type Unit = "lb" | "kg";

/** A set's numbers, or a row's for each set: reps or seconds, and a weight where there is one. */
export interface Numbers {
  reps?: number;
  seconds?: number;
  weight?: { amount: number; unit: Unit };
}

export interface WorkoutRow {
  exerciseID: string;
  exerciseName: string;
  sets?: number;
  each: Numbers;
  /** Seconds, when set by hand; nil while Auto. */
  rest?: number;
  supersetID?: string;
  roundRest?: number;
}

export interface Workout {
  key: string;
  name: string;
  rows: WorkoutRow[];
}

export interface LoggedSet {
  exerciseID: string;
  /** Nil for a set logged before the app kept names. */
  exerciseName?: string;
  round: number;
  side?: "left" | "right";
  done: Numbers;
  planned: Numbers;
}

export interface Session {
  key: string;
  workoutID?: string;
  workoutName: string;
  startedAt: Date;
  endedAt: Date;
  pausedSeconds: number;
  timeZone?: string;
  sets: LoggedSet[];
}

export interface Records {
  workouts: Workout[];
  /** Finished ones, oldest first. */
  sessions: Session[];
  /** Created exercises' names, by id. */
  createdNames: Map<string, string>;
  /** Records, and sets within them, this server could not read. */
  unread: number;
}

type Fields = Record<string, unknown>;

const isFields = (value: unknown): value is Fields =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const text = (value: unknown) => (typeof value === "string" ? value : undefined);
const count = (value: unknown) => (Number.isInteger(value) ? value as number : undefined);
const number = (value: unknown) => (typeof value === "number" && Number.isFinite(value) ? value : undefined);

function date(value: unknown): Date | undefined {
  const parsed = typeof value === "string" ? new Date(value) : undefined;
  return parsed && !Number.isNaN(parsed.getTime()) ? parsed : undefined;
}

/** The stored reps, seconds, weight, and unit under `prefix` ("" or "planned"). */
function numbers(fields: Fields, prefix: "" | "planned"): Numbers | undefined {
  const name = (field: string) => (prefix ? prefix + field[0].toUpperCase() + field.slice(1) : field);
  const reps = count(fields[name("reps")]);
  const seconds = count(fields[name("seconds")]);
  const amount = number(fields[name("weight")]);
  const unit = text(fields[name("weightUnit")]);
  if (amount !== undefined && unit !== "lb" && unit !== "kg") return undefined;
  const weight = amount === undefined ? undefined : { amount, unit: unit as Unit };
  return { reps, seconds, weight };
}

function workoutRow(fields: unknown): WorkoutRow | undefined {
  if (!isFields(fields)) return undefined;
  const exerciseID = text(fields.exerciseID);
  const each = numbers(fields, "");
  if (exerciseID === undefined || each === undefined) return undefined;
  return {
    exerciseID,
    exerciseName: text(fields.exerciseName) ?? exerciseID,
    sets: count(fields.sets),
    each,
    rest: fields.isRestAuto === false ? count(fields.rest) : undefined,
    supersetID: text(fields.supersetID)?.toLowerCase(),
    roundRest: fields.isRoundRestAuto === false ? count(fields.roundRest) : undefined,
  };
}

function loggedSet(fields: unknown): LoggedSet | undefined {
  if (!isFields(fields)) return undefined;
  const exerciseID = text(fields.exerciseID);
  const round = count(fields.round);
  const done = numbers(fields, "");
  const planned = numbers(fields, "planned");
  if (exerciseID === undefined || round === undefined || !done || !planned) return undefined;
  if (done.reps === undefined && done.seconds === undefined) return undefined;
  const side = fields.side === "left" || fields.side === "right" ? fields.side : undefined;
  return { exerciseID, exerciseName: text(fields.exerciseName), round, side, done, planned };
}

export function readRows(rows: RecordRow[]): Records {
  const records: Records = { workouts: [], sessions: [], createdNames: new Map(), unread: 0 };
  for (const row of rows) {
    const payload = row.payload;
    if (row.format !== 1 || !isFields(payload)) {
      records.unread += 1;
      continue;
    }
    if (row.kind === "workout" && Array.isArray(payload.rows)) {
      const rows = payload.rows.map(workoutRow);
      records.unread += rows.filter((one) => !one).length;
      records.workouts.push({
        key: row.key.toLowerCase(),
        name: text(payload.name) ?? "",
        rows: rows.filter((one) => one !== undefined),
      });
    } else if (row.kind === "workoutSession" && Array.isArray(payload.sets)) {
      const startedAt = date(payload.startedAt);
      const endedAt = date(payload.endedAt);
      if (!startedAt || !endedAt) {
        records.unread += 1;
        continue;
      }
      const sets = payload.sets.map(loggedSet);
      records.unread += sets.filter((one) => !one).length;
      records.sessions.push({
        key: row.key.toLowerCase(),
        workoutID: text(payload.workoutID)?.toLowerCase(),
        workoutName: text(payload.workoutName) ?? "",
        startedAt,
        endedAt,
        pausedSeconds: number(payload.pausedSeconds) ?? 0,
        timeZone: validTimeZone(text(payload.timeZone)),
        sets: sets.filter((one) => one !== undefined),
      });
    } else if (row.kind === "exercise" && typeof payload.name === "string") {
      records.createdNames.set(row.key, payload.name);
    } else {
      records.unread += 1;
    }
  }
  records.sessions.sort((one, other) => one.startedAt.getTime() - other.startedAt.getTime());
  return records;
}

function validTimeZone(zone: string | undefined): string | undefined {
  if (!zone) return undefined;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: zone });
    return zone;
  } catch {
    return undefined;
  }
}
