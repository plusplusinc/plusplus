// A Supabase-shaped Postgres in memory (PGlite): the shim, then every migration in order, and
// queries run the way PostgREST runs them, in a transaction as the token's role with its claims.
import { readdirSync, readFileSync } from "node:fs";
import { PGlite, type Transaction } from "@electric-sql/pglite";
import type { Database, RecordRow } from "../supabase/functions/mcp/database.ts";

const root = new URL("..", import.meta.url);

export async function openTestDatabase(): Promise<PGlite> {
  const db = new PGlite();
  await db.exec(readFileSync(new URL("test/supabase-shim.sql", root), "utf8"));
  const migrations = new URL("supabase/migrations/", root);
  for (const file of readdirSync(migrations).filter((name) => name.endsWith(".sql")).sort()) {
    await db.exec(readFileSync(new URL(file, migrations), "utf8"));
  }
  return db;
}

export type Claims = Record<string, unknown>;

/** Runs `body` as PostgREST would for a request with these claims: anon when they have no role. */
export async function as<T>(db: PGlite, claims: Claims, body: (tx: Transaction) => Promise<T>): Promise<T> {
  const role = claims.role === "authenticated" ? "authenticated" : "anon";
  return db.transaction(async (tx) => {
    await tx.query("select set_config('request.jwt.claims', $1, true)", [JSON.stringify(claims)]);
    await tx.exec(`set local role ${role}`);
    return body(tx);
  });
}

/** The MCP server's database, over PGlite instead of the Supabase API, calling the same functions. */
export function pgliteDatabase(db: PGlite, claims: Claims): Database {
  return {
    async aiConnectionAllowed() {
      const result = await as(db, claims, (tx) =>
        tx.query<{ allowed: boolean }>("select public.ai_connection_allowed() as allowed"));
      return result.rows[0]?.allowed === true;
    },
    async readRecords(kinds) {
      const result = await as(db, claims, (tx) =>
        tx.query<RecordRow>("select * from public.read_records($1)", [kinds]));
      return result.rows;
    },
  };
}
