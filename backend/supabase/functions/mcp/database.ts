// What the MCP server reads, as the signed-in person: both calls are Postgres functions in the
// migration, so the database's row rules decide what comes back.
import { createClient } from "@supabase/supabase-js";

export type RecordKind = "workout" | "workoutSession" | "exercise" | "customization" | "equipment" | "weekPlan";

export interface RecordRow {
  kind: string;
  key: string;
  format: number;
  payload: unknown;
}

export interface Database {
  aiConnectionAllowed(): Promise<boolean>;
  /** The person's records of these kinds that are not deleted. */
  readRecords(kinds: RecordKind[]): Promise<RecordRow[]>;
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
    async aiConnectionAllowed() {
      const { data, error } = await client.rpc("ai_connection_allowed");
      if (error) throw new Error(`ai_connection_allowed: ${error.message}`);
      return data === true;
    },
    async readRecords(kinds) {
      const { data, error } = await client.rpc("read_records", { kinds });
      if (error) throw new Error(`read_records: ${error.message}`);
      return data as RecordRow[];
    },
  };
}
