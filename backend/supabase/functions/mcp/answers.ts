// The tools' answers: short text an AI app can answer from, with names, units, and dates in the
// person's time zone. Pure functions of the records, so they are tested without a server.
import type { Started } from "./database.ts";
import type { LoggedSet, Numbers, Records, Session, Workout } from "./payloads.ts";

// Dates

const DAY = /^(\d{4})-(\d{2})-(\d{2})$/;

/** The zone to show and read dates in: the one asked for, else the account's, else UTC. */
export function personZone(records: Pick<Records, "accountZone">, asked?: string): string {
  if (asked && isZone(asked)) return asked;
  return records.accountZone && isZone(records.accountZone) ? records.accountZone : "UTC";
}

/** What an answer adds at its end: the records it skipped, and a UTC that nobody chose. */
function notes(records: Records, asked?: string): string {
  const utc = personZone(records, asked) === "UTC" && asked !== "UTC" &&
      !(records.accountZone && isZone(records.accountZone))
    ? "\n\nDates are in UTC: the account has no time zone set yet."
    : "";
  return utc + unreadNote(records);
}

function isZone(zone: string): boolean {
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: zone });
    return true;
  } catch {
    return false;
  }
}

/** The wall clock in `zone` at `date`, read as if it were UTC, in milliseconds. */
function wallClock(date: Date, zone: string): number {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-US", {
      timeZone: zone,
      hourCycle: "h23",
      year: "numeric",
      month: "numeric",
      day: "numeric",
      hour: "numeric",
      minute: "numeric",
      second: "numeric",
    }).formatToParts(date).map((part) => [part.type, Number(part.value)]),
  );
  return Date.UTC(parts.year, parts.month - 1, parts.day, parts.hour, parts.minute, parts.second);
}

/** Midnight starting `day` ("2026-12-15") in `zone`. */
function startOfDay(day: string, zone: string): Date {
  const [, year, month, date] = DAY.exec(day)!.map(Number);
  const wall = Date.UTC(year, month - 1, date);
  let instant = wall;
  for (let pass = 0; pass < 2; pass += 1) {
    instant = wall - (wallClock(new Date(instant), zone) - instant);
  }
  return new Date(instant);
}

/** The day `date` falls on in `zone`, as "2026-12-15". */
function dayOf(date: Date, zone: string): string {
  return new Date(wallClock(date, zone)).toISOString().slice(0, 10);
}

function addDays(day: string, days: number): string {
  const [, year, month, date] = DAY.exec(day)!.map(Number);
  return new Date(Date.UTC(year, month - 1, date + days)).toISOString().slice(0, 10);
}

const plain = (text: string) => text.replace(/\u202f/g, " ");

function dayLabel(date: Date, zone: string): string {
  return plain(new Intl.DateTimeFormat("en-US", {
    timeZone: zone,
    weekday: "short",
    month: "short",
    day: "numeric",
    year: "numeric",
  }).format(date));
}

function timeLabel(date: Date, zone: string): string {
  return plain(new Intl.DateTimeFormat("en-US", { timeZone: zone, hour: "numeric", minute: "2-digit" }).format(date));
}

function minutes(session: Session): string {
  const total = Math.round(
    ((session.endedAt.getTime() - session.startedAt.getTime()) / 1000 - session.pausedSeconds) / 60,
  );
  return total < 60 ? `${total} min` : `${Math.floor(total / 60)} h ${total % 60} min`;
}

/** The sessions started on days `from` to `to`, inclusive, in `zone`. */
function sessionsBetween(records: Records, from: string, to: string, zone: string): Session[] {
  const start = startOfDay(from, zone).getTime();
  const end = startOfDay(addDays(to, 1), zone).getTime();
  return records.sessions.filter((session) => {
    const time = session.startedAt.getTime();
    return time >= start && time < end;
  });
}

export class AnswerError extends Error {}

/** A real calendar day from 1970 to 2999: no February 30th rolling into March. */
function isDay(day: string): boolean {
  const match = DAY.exec(day);
  if (!match) return false;
  const [, year, month, date] = match.map(Number);
  return year >= 1970 && year < 3000 && new Date(Date.UTC(year, month - 1, date)).toISOString().slice(0, 10) === day;
}

/** `from` and `to` checked, `to` defaulting to today in `zone` and `from` to `defaultDays` before it. */
function range(from: string | undefined, to: string | undefined, zone: string, now: Date, defaultDays: number) {
  for (const day of [from, to]) {
    if (day !== undefined && !isDay(day)) throw new AnswerError(`"${day}" is not a date like 2026-12-15.`);
  }
  const last = to ?? dayOf(now, zone);
  const first = from ?? addDays(last, -defaultDays);
  if (first > last) throw new AnswerError(`${first} is after ${last}.`);
  return { first, last };
}

/** workout_history's days: the ones asked for, else the last seven, today included. */
function historyDays(zone: string, now: Date, from?: string, to?: string) {
  return range(from, to, zone, now, 6);
}

/** exercise_history's days: the ones asked for, else undefined for all time. */
function exerciseDays(zone: string, now: Date, from?: string, to?: string) {
  return from || to ? range(from ?? "1970-01-01", to, zone, now, 0) : undefined;
}

/** The instants those days span in `zone`, for the database to read only those sessions. */
function started(days: { first: string; last: string } | undefined, zone: string): Started | undefined {
  return days && { from: startOfDay(days.first, zone), before: startOfDay(addDays(days.last, 1), zone) };
}

export const historyWindow = (zone: string, now: Date, from?: string, to?: string) =>
  started(historyDays(zone, now, from, to), zone);
export const exerciseWindow = (zone: string, now: Date, from?: string, to?: string) =>
  started(exerciseDays(zone, now, from, to), zone);

function rangeLabel(first: string, last: string, zone: string): string {
  return `from ${dayLabel(startOfDay(first, zone), zone)} to ${dayLabel(startOfDay(last, zone), zone)}`;
}

// Numbers

function amount(value: number): string {
  return Number.isInteger(value) ? String(value) : String(Math.round(value * 100) / 100);
}

function duration(seconds: number): string {
  if (seconds < 60) return `${seconds} s`;
  const rest = seconds % 60;
  return rest === 0 ? `${seconds / 60} min` : `${Math.floor(seconds / 60)} min ${rest} s`;
}

function measure(numbers: Numbers): { value: number; text: (bare: boolean) => string } {
  if (numbers.seconds !== undefined && numbers.reps === undefined) {
    const seconds = numbers.seconds;
    return { value: seconds, text: () => duration(seconds) };
  }
  const reps = numbers.reps ?? 0;
  return { value: reps, text: (bare) => (bare ? String(reps) : `${reps} ${reps === 1 ? "rep" : "reps"}`) };
}

const weightText = (numbers: Numbers) =>
  numbers.weight ? ` at ${amount(numbers.weight.amount)} ${numbers.weight.unit}` : "";

function kilograms(numbers: Numbers): number {
  const weight = numbers.weight;
  if (!weight) return 0;
  return weight.unit === "kg" ? weight.amount : weight.amount * 0.45359237;
}

/** A plan's sets, "3 × 8 reps at 50 lb", or "3 × 45 s". */
function planText(sets: number | undefined, each: Numbers): string {
  const times = sets === undefined ? "" : `${sets} × `;
  return `${times}${measure(each).text(false)}${weightText(each)}`;
}

/** One round of an exercise in a session: its sets, one per side for one done per side. */
interface Round {
  done: Numbers;
  planned: Numbers;
  /** "12/10" when the sides differ. */
  sides?: string;
  perSide: boolean;
}

function rounds(sets: LoggedSet[]): Round[] {
  const byRound = new Map<number, LoggedSet[]>();
  for (const set of sets) byRound.set(set.round, [...(byRound.get(set.round) ?? []), set]);
  return [...byRound.values()].map((sides) => {
    // A round counts as its lesser side, since "each side" claims both did it.
    const counted = sides.reduce((least, side) =>
      measure(side.done).value < measure(least.done).value ? side : least
    );
    const values = sides.map((side) => measure(side.done).value);
    const timed = counted.done.reps === undefined;
    return {
      done: counted.done,
      planned: counted.planned,
      sides: new Set(values).size > 1 ? values.join("/") + (timed ? " s" : "") : undefined,
      perSide: sides.some((side) => side.side !== undefined),
    };
  });
}

const sameNumbers = (one: Numbers, other: Numbers) =>
  one.reps === other.reps && one.seconds === other.seconds &&
  one.weight?.amount === other.weight?.amount && one.weight?.unit === other.weight?.unit;

/** An exercise's sets in one session: "3 × 8 reps at 50 lb", "10, 9, 8 reps", and so on. */
function roundsText(all: Round[]): string {
  const first = all[0];
  const perSide = all.some((round) => round.perSide) ? " each side" : "";
  const sameWeight = all.every((round) => weightText(round.done) === weightText(first.done));
  const timed = first.done.reps === undefined;
  let done: string;
  if (all.every((round) => sameNumbers(round.done, first.done) && !round.sides)) {
    done = `${all.length} × ${measure(first.done).text(false)}${weightText(first.done)}`;
  } else if (sameWeight) {
    const values = all.map((round) => round.sides ?? measure(round.done).text(!timed));
    done = `${values.join(", ")}${timed ? "" : " reps"}${weightText(first.done)}`;
  } else {
    done = all.map((round) => `${round.sides ?? measure(round.done).text(false)}${weightText(round.done)}`).join(", ");
  }
  const planned = all.every((round) => sameNumbers(round.planned, first.planned)) &&
      !all.every((round) => sameNumbers(round.done, round.planned) && !round.sides)
    ? `, planned ${all.length} × ${measure(first.planned).text(false)}${weightText(first.planned)}`
    : "";
  return `${done}${perSide}${planned}`;
}

// Names

/** Names fold like the app's search: letters and digits only, any case or accent. */
function fold(name: string): string {
  return name.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
}

function namer(records: Records): (set: LoggedSet) => string {
  const names = new Map(records.createdNames);
  for (const workout of records.workouts) {
    for (const row of workout.rows) names.set(row.exerciseID, row.exerciseName);
  }
  return (set) => {
    if (set.exerciseName) return set.exerciseName;
    const known = names.get(set.exerciseID);
    if (known) return known;
    const words = set.exerciseID.replace(/^created:.*/, "Exercise").replace(/-/g, " ");
    return words[0].toUpperCase() + words.slice(1);
  };
}

function workoutName(workout: Workout): string {
  if (workout.name) return workout.name;
  const names = workout.rows.slice(0, 3).map((row) => row.exerciseName).join(", ");
  return names ? `Unnamed workout (${names}${workout.rows.length > 3 ? ", …" : ""})` : "Unnamed workout";
}

function unreadNote(records: Records): string {
  return records.unread === 0
    ? ""
    : `\n\n${records.unread} saved item${records.unread === 1 ? "" : "s"} could not be read by this server and ${records.unread === 1 ? "is" : "are"} left out.`;
}

// Answers

export function listWorkouts(records: Records): string {
  const zone = personZone(records);
  if (records.workouts.length === 0) return "No saved workouts yet." + notes(records);
  const done = (workout: Workout) => records.sessions.filter((session) => session.workoutID === workout.key);
  const lines = records.workouts
    .map((workout) => ({ workout, sessions: done(workout) }))
    .sort((one, other) =>
      (other.sessions.at(-1)?.startedAt.getTime() ?? 0) - (one.sessions.at(-1)?.startedAt.getTime() ?? 0) ||
      workoutName(one.workout).localeCompare(workoutName(other.workout))
    )
    .map(({ workout, sessions }) => {
      const supersetRows = workout.rows.filter((row) => row.supersetID).length;
      const superset = supersetRows ? `, ${supersetRows} of them in supersets` : "";
      const exercises = `${workout.rows.length} exercise${workout.rows.length === 1 ? "" : "s"}${superset}`;
      const last = sessions.at(-1);
      const history = last
        ? `Done ${sessions.length} time${sessions.length === 1 ? "" : "s"}, last on ${dayLabel(last.startedAt, zone)}.`
        : "Not done yet.";
      return `- ${workoutName(workout)}: ${exercises}. ${history}`;
    });
  const count = records.workouts.length;
  return `${count} saved workout${count === 1 ? "" : "s"} (dates in ${zone}):\n${lines.join("\n")}` +
    notes(records);
}

export function getWorkout(records: Records, asked: string): string {
  const query = fold(asked);
  const byKey = records.workouts.filter((workout) => workout.key === asked.toLowerCase());
  const exact = records.workouts.filter((workout) => fold(workoutName(workout)) === query);
  const partial = records.workouts.filter((workout) => query && fold(workoutName(workout)).includes(query));
  const found = byKey.length ? byKey : exact.length ? exact : partial;
  if (found.length === 0) {
    const names = records.workouts.map((workout) => `- ${workoutName(workout)}`).join("\n");
    return `No saved workout matches "${asked}".${names ? ` The saved ones:\n${names}` : ""}`;
  }
  if (found.length > 1) {
    return `${found.length} workouts match "${asked}"; ask for one:\n` +
      found.map((workout) => `- ${workoutName(workout)}`).join("\n");
  }
  const workout = found[0];
  const lines: string[] = [];
  let number = 0;
  for (let index = 0; index < workout.rows.length; index += 1) {
    const row = workout.rows[index];
    number += 1;
    if (!row.supersetID) {
      const rest = row.rest === undefined ? "" : `, rest ${duration(row.rest)}`;
      lines.push(`${number}. ${row.exerciseName}: ${planText(row.sets, row.each)}${rest}`);
      continue;
    }
    const members = [];
    while (index < workout.rows.length && workout.rows[index].supersetID === row.supersetID) {
      members.push(workout.rows[index]);
      index += 1;
    }
    index -= 1;
    const roundRest = row.roundRest === undefined ? "" : `, rest ${duration(row.roundRest)} after each round`;
    lines.push(`${number}. Superset of ${members.length}${roundRest}:`);
    members.forEach((member, place) =>
      lines.push(`   ${String.fromCharCode(97 + place)}. ${member.exerciseName}: ${planText(member.sets, member.each)}`)
    );
  }
  const sessions = records.sessions.filter((session) => session.workoutID === workout.key);
  const zone = personZone(records);
  const last = sessions.at(-1);
  const footer = last ? `\nLast done ${dayLabel(last.startedAt, zone)}; done ${sessions.length} times in all.` : "\nNot done yet.";
  const restNote = "\nA rest not shown follows the reps or time, as the app sets it.";
  return `${workoutName(workout)}\n${lines.join("\n")}${footer}${restNote}` + notes(records);
}

function sessionText(session: Session, name: (set: LoggedSet) => string, zone: string): string {
  const heading = `${dayLabel(session.startedAt, zone)}, ${timeLabel(session.startedAt, zone)}, ${minutes(session)}: ` +
    (session.workoutName || "Unnamed workout");
  const byExercise = new Map<string, LoggedSet[]>();
  for (const set of session.sets) {
    const key = name(set);
    byExercise.set(key, [...(byExercise.get(key) ?? []), set]);
  }
  const lines = [...byExercise].map(([exercise, sets]) => `- ${exercise}: ${roundsText(rounds(sets))}`);
  return [heading, ...lines].join("\n");
}

const sessionLimit = 40;

export function history(records: Records, now: Date, from?: string, to?: string, asked?: string): string {
  const zone = personZone(records, asked);
  const { first, last } = historyDays(zone, now, from, to);
  const sessions = sessionsBetween(records, first, last, zone);
  const label = `${rangeLabel(first, last, zone)} (${zone})`;
  if (sessions.length === 0) return `No workouts ${label}.` + notes(records, asked);
  const name = namer(records);
  const shown = sessions.slice(-sessionLimit);
  const more = sessions.length > shown.length
    ? `\n\nThe ${sessions.length - shown.length} earlier ones are left out; ask for a shorter range.`
    : "";
  return `${sessions.length} workout${sessions.length === 1 ? "" : "s"} ${label}:\n\n` +
    shown.map((session) => sessionText(session, name, zone)).join("\n\n") + more + notes(records, asked);
}

export function exerciseHistory(
  records: Records,
  now: Date,
  asked: string,
  from?: string,
  to?: string,
  askedZone?: string,
): string {
  const zone = personZone(records, askedZone);
  const name = namer(records);
  const query = fold(asked);
  const logged = new Set(records.sessions.flatMap((session) => session.sets.map(name)));
  const exact = [...logged].filter((one) => fold(one) === query);
  const matches = exact.length ? exact : [...logged].filter((one) => query && fold(one).includes(query));
  const { first, last } = exerciseDays(zone, now, from, to) ?? { first: "1970-01-01", last: dayOf(now, zone) };
  const since = from || to ? ` ${rangeLabel(first, last, zone)}` : "";
  if (matches.length === 0) {
    // With a range, only its sessions were read, so say so rather than "never".
    if (since) return `No logged sets of "${asked}"${since}.`;
    const created = [...records.createdNames.values()].find((one) => fold(one) === query);
    if (created) return `${created} is one of your exercises, with no sets logged yet.`;
    return `No logged sets of "${asked}". Exercises with logged sets: ${[...logged].sort().join(", ")}.`;
  }
  if (matches.length > 1) return `${matches.length} exercises match "${asked}"; ask for one: ${matches.sort().join(", ")}.`;
  const exercise = matches[0];
  const sessions = sessionsBetween(records, first, last, zone)
    .map((session) => ({ session, rounds: rounds(session.sets.filter((set) => name(set) === exercise)) }))
    .filter(({ rounds }) => rounds.length > 0);
  if (sessions.length === 0) return `No sets of ${exercise}${since}.`;
  // The best of every session in range, though only the latest are listed.
  let best: { round: Round; date: Date } | undefined;
  for (const { session, rounds } of sessions) {
    for (const round of rounds) {
      const better = !best || kilograms(round.done) > kilograms(best.round.done) ||
        (kilograms(round.done) === kilograms(best.round.done) && measure(round.done).value > measure(best.round.done).value);
      if (better) best = { round, date: session.startedAt };
    }
  }
  const lines = sessions.slice(-sessionLimit)
    .map(({ session, rounds }) => `- ${dayLabel(session.startedAt, zone)}: ${roundsText(rounds)}`);
  const top = best ? `\nBest set: ${measure(best.round.done).text(false)}${weightText(best.round.done)}, on ${dayLabel(best.date, zone)}.` : "";
  const more = sessions.length > sessionLimit ? `\nOnly the latest ${sessionLimit} are listed; ask for a shorter range.` : "";
  return `${exercise}: ${sessions.length} workout${sessions.length === 1 ? "" : "s"}${since} (${zone}).\n` +
    lines.join("\n") + top + more + notes(records, askedZone);
}
