// What the MCP server reads, as the signed-in person: each call is a Postgres function in the
// migration, so the database's row rules decide what comes back.
import { createClient } from "@supabase/supabase-js";

export type RecordKind = "workout" | "workoutSession" | "exercise" | "customization" | "equipment" | "weekPlan";

export interface RecordRow {
  kind: string;
  key: string;
  format: number;
  payload: unknown;
}

export type AccessState = "on" | "off" | "revoked";

/** Anything but a known state reads as revoked: closed, not open. */
export const accessState = (value: unknown): AccessState => value === "on" || value === "off" ? value : "revoked";

/** Sessions started in [from, before), either end open. */
export interface Started {
  from?: Date;
  before?: Date;
}

export interface Database {
  /**
   * Whether this token may read: "revoked" when its approval or session is gone, "off" when the
   * account's AI connection is off, else "on".
   */
  accessState(): Promise<AccessState>;
  /** Every one of the person's records of these kinds that is not deleted. */
  readRecords(kinds: RecordKind[], started?: Started): Promise<RecordRow[]>;
  /** The account's IANA time zone, as the app last set it; undefined for none. */
  timeZone(): Promise<string | undefined>;
}

export const pageSize = 1000;

/**
 * Every row of a read, page after page until one comes back empty. The API may cap a response
 * below the page asked for (hosted Supabase's limit is 1,000 rows), so a short page is not the
 * end: only an empty one is.
 */
export async function readAll(page: (offset: number, limit: number) => Promise<RecordRow[]>): Promise<RecordRow[]> {
  const rows: RecordRow[] = [];
  for (;;) {
    const next = await page(rows.length, pageSize);
    if (next.length === 0) return rows;
    rows.push(...next);
  }
}

/**
 * The database through Supabase's API with the person's own token, so every query runs as them
 * under row-level security. `publishableKey` is the project's public key, never a service key.
 */
export function supabaseDatabase(url: string, publishableKey: string, token: string): Database {
  const client = createClient(url, publishableKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  return {
    async accessState() {
      const { data, error } = await client.rpc("ai_access_state");
      if (error) throw new Error(`ai_access_state: ${error.message}`);
      return accessState(data);
    },
    async timeZone() {
      const { data, error } = await client.rpc("account_time_zone");
      if (error) throw new Error(`account_time_zone: ${error.message}`);
      return typeof data === "string" ? data : undefined;
    },
    readRecords(kinds, started = {}) {
      return readAll(async (offset, limit) => {
        const { data, error } = await client.rpc("read_records", {
          kinds,
          started_from: started.from?.toISOString() ?? null,
          started_before: started.before?.toISOString() ?? null,
        }).range(offset, offset + limit - 1);
        if (error) throw new Error(`read_records: ${error.message}`);
        return data as RecordRow[];
      });
    },
  };
}
