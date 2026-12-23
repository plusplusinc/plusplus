// The MCP server as one web-standard handler, Request in and Response out, so the same code runs
// on Supabase's Deno edge runtime and under node in the tests. It checks the bearer token as an
// OAuth resource server (the MCP authorization spec), then the account's AI access, then serves
// the read-only tools as the signed-in person.
import { createMcpHandler, McpServer } from "@modelcontextprotocol/server";
import { errors, type JWTPayload, type JWTVerifyGetKey, jwtVerify } from "jose";
import { z } from "zod";
import {
  AnswerError,
  exerciseHistory,
  exerciseWindow,
  getWorkout,
  history,
  historyWindow,
  listWorkouts,
  personZone,
} from "./answers.ts";
import type { Database, Started } from "./database.ts";
import { readRows, type Records } from "./payloads.ts";

export interface ServerConfig {
  /**
   * The MCP server's canonical URL, as AI apps are given it, and the `aud` an accepted token
   * must carry: the migration's access token hook adds it to every token Supabase issues to an
   * AI app, as the issuer with `/auth/v1` swapped for `/functions/v1/mcp`. The app's own
   * sign-in tokens lack it.
   */
  resource: string;
  /** Supabase Auth's issuer, `https://<ref>.supabase.co/auth/v1`. */
  issuer: string;
  keys: JWTVerifyGetKey;
  /** The database as the person this token is for. */
  database: (token: string, claims: JWTPayload) => Database;
  now?: () => Date;
}

const DATE = z.string().describe("A day, as YYYY-MM-DD, in the person's time zone.");
const ZONE = z.string().describe(
  "Optional IANA time zone, such as America/New_York, to read and show dates in. Defaults to the account's.",
);

function tools(database: Database, now: () => Date): McpServer {
  const server = new McpServer(
    { name: "plusplus", title: "PlusPlus", version: "0.1.0" },
    {
      instructions: "PlusPlus is a workout tracker. These tools read the signed-in person's saved workouts " +
        "and the workouts they have done, read only. Weights carry their units; dates are in the person's time zone.",
    },
  );
  /** Reads the account's zone, then only the sessions `window` names in it, then answers. */
  const answer = async (
    make: (records: Records) => string,
    window?: { asked?: string; started: (zone: string) => Started | undefined },
  ) => {
    try {
      const accountZone = await database.timeZone();
      const started = window?.started(personZone({ accountZone }, window.asked));
      const rows = await database.readRecords(["workout", "workoutSession", "exercise"], started);
      return { content: [{ type: "text" as const, text: make({ ...readRows(rows), accountZone }) }] };
    } catch (error) {
      if (error instanceof AnswerError) return { content: [{ type: "text" as const, text: error.message }], isError: true };
      throw error;
    }
  };
  const readOnly = { readOnlyHint: true, openWorldHint: false };

  server.registerTool("list_workouts", {
    title: "List workouts",
    description: "The person's saved workouts: each one's name, how many exercises it has, and when it was last done.",
    annotations: readOnly,
  }, () => answer((records) => listWorkouts(records)));

  server.registerTool("get_workout", {
    title: "Get a workout",
    description: "One saved workout's exercises in order, with sets, reps or time, weight, rest, and supersets.",
    inputSchema: z.object({ workout: z.string().describe("The workout's name, or part of it.") }),
    annotations: readOnly,
  }, ({ workout }) => answer((records) => getWorkout(records, workout)));

  server.registerTool("workout_history", {
    title: "Workout history",
    description: "The workouts done between two days, inclusive, with every exercise's sets as done. " +
      "Defaults to the last seven days.",
    inputSchema: z.object({ from: DATE.optional(), to: DATE.optional(), timeZone: ZONE.optional() }),
    annotations: readOnly,
  }, ({ from, to, timeZone }) =>
    answer((records) => history(records, now(), from, to, timeZone), {
      asked: timeZone,
      started: (zone) => historyWindow(zone, now(), from, to),
    }));

  server.registerTool("exercise_history", {
    title: "Exercise history",
    description: "One exercise's sets in every workout it was done in, and its best set. " +
      "Optionally only between two days, inclusive.",
    inputSchema: z.object({
      exercise: z.string().describe("The exercise's name, or part of it."),
      from: DATE.optional(),
      to: DATE.optional(),
      timeZone: ZONE.optional(),
    }),
    annotations: readOnly,
  }, ({ exercise, from, to, timeZone }) =>
    answer((records) => exerciseHistory(records, now(), exercise, from, to, timeZone), {
      asked: timeZone,
      started: (zone) => exerciseWindow(zone, now(), from, to),
    }));

  return server;
}

const SCOPE = "openid";

const json = (body: unknown, status: number, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", ...headers } });

export function createServer(config: ServerConfig): (request: Request) => Promise<Response> {
  const metadataURL = `${config.resource}/oauth-protected-resource`;
  const now = config.now ?? (() => new Date());
  // The scope an AI app should ask for (the MCP spec's scope selection), the least Supabase's
  // OAuth server takes: openid shares only the account's id. Workouts are not a scope; the
  // database's rules decide those.
  const challenge = (detail?: string) =>
    detail
      ? `Bearer error="invalid_token", error_description="${detail}", scope="${SCOPE}", resource_metadata="${metadataURL}"`
      : `Bearer scope="${SCOPE}", resource_metadata="${metadataURL}"`;
  const refuse = (detail?: string) =>
    json({ error: detail ? "invalid_token" : "unauthorized", error_description: detail ?? "Sign in first." }, 401, {
      "WWW-Authenticate": challenge(detail),
    });

  return async (request) => {
    const path = new URL(request.url).pathname;
    if (path.endsWith("/oauth-protected-resource")) {
      // RFC 9728's document, at the path Supabase's own MCP helpers use, since an edge function
      // can't serve the host's /.well-known.
      return json({
        resource: config.resource,
        authorization_servers: [config.issuer],
        bearer_methods_supported: ["header"],
        scopes_supported: [SCOPE],
        resource_name: "PlusPlus",
      }, 200);
    }

    const header = request.headers.get("Authorization") ?? "";
    const token = /^Bearer (\S+)$/i.exec(header)?.[1];
    if (!token) return refuse();
    let claims: JWTPayload;
    try {
      ({ payload: claims } = await jwtVerify(token, config.keys, {
        issuer: config.issuer,
        audience: config.resource,
        // The asymmetric keys a Supabase project signs with; never HS256's shared secret.
        algorithms: ["ES256", "RS256"],
        currentDate: now(),
      }));
    } catch (error) {
      // The signing keys couldn't be fetched: the token may be fine, so not a 401, which would
      // send the AI app to sign in again.
      if (!(error instanceof errors.JOSEError) || error instanceof errors.JWKSTimeout || error instanceof errors.JWKSInvalid) {
        return json({ error: "temporarily_unavailable", error_description: "Try again shortly." }, 503);
      }
      const detail = error instanceof errors.JWTExpired
        ? "The token has expired."
        : error instanceof errors.JWTClaimValidationFailed && error.claim === "aud"
        ? "The token is not for this server."
        : "The token is not valid.";
      return refuse(detail);
    }
    // Only a token issued to an AI app through the OAuth server: the app's own sign-in has no
    // client_id, and is never accepted here.
    if (typeof claims.client_id !== "string" || claims.role !== "authenticated" || !claims.sub) {
      return refuse("The token was not issued to an AI app.");
    }

    const database = config.database(token, claims);
    const access = await database.accessState();
    // The person removed this app's approval or signed it out: a 401, so the app signs in again.
    if (access === "revoked") return refuse("The approval for this app was removed.");
    if (access !== "on") {
      // A 403 with no challenge, so the AI app does not loop through sign-in again.
      return json({
        jsonrpc: "2.0",
        id: null,
        error: { code: -32001, message: "The AI connection is not switched on for this PlusPlus account." },
      }, 403);
    }
    const handler = createMcpHandler(() => tools(database, now));
    return handler.fetch(request, {
      authInfo: { token, clientId: claims.client_id, scopes: [], expiresAt: claims.exp },
    });
  };
}
