// The test world: the migration in PGlite with the seed loaded, and tokens like Supabase Auth's,
// signed by a key the tests hold.
import type { PGlite } from "@electric-sql/pglite";
import { createLocalJWKSet, exportJWK, generateKeyPair, type JWTPayload, SignJWT } from "jose";
import { openTestDatabase } from "./db.ts";
import { seedRecords } from "./seed.ts";

export const personA = "0a000000-0000-4000-8000-00000000000a";
export const personB = "0b000000-0000-4000-8000-00000000000b";
/** Has records of their own and no access record. */
export const personC = "0c000000-0000-4000-8000-00000000000c";
export const issuer = "https://test-project.supabase.co/auth/v1";
/** A Tuesday afternoon, the day after the seed's last workout. */
export const now = new Date("2026-12-22T15:00:00Z");

export async function seededDatabase(): Promise<PGlite> {
  const db = await openTestDatabase();
  await db.query("insert into auth.users values ($1), ($2), ($3)", [personA, personB, personC]);
  const records = [
    ...seedRecords(personA, personB),
    ...seedRecords(personC, personB).filter((record) => record.owner === personC),
  ];
  for (const record of records) {
    await db.query(
      "insert into public.records (owner, kind, key, format, payload, deleted_at) values ($1, $2, $3, $4, $5, $6)",
      [record.owner, record.kind, record.key, record.format, JSON.stringify(record.payload), record.deletedAt ?? null],
    );
  }
  await db.query("insert into public.ai_access (owner, allowed) values ($1, true), ($2, true)", [personA, personB]);
  return db;
}

export async function signer() {
  const { privateKey, publicKey } = await generateKeyPair("ES256");
  const jwk = { ...(await exportJWK(publicKey)), kid: "test", alg: "ES256" };
  const keys = createLocalJWKSet({ keys: [jwk] });
  /** A token as Supabase's OAuth server issues one to an AI app, with `changes` applied. */
  const token = (sub: string, changes: JWTPayload = {}) =>
    new SignJWT({ role: "authenticated", client_id: "ai-app-client", ...changes })
      .setProtectedHeader({ alg: "ES256", kid: "test" })
      .setIssuer((changes.iss as string) ?? issuer)
      .setAudience((changes.aud as string) ?? "authenticated")
      .setSubject(sub)
      .setIssuedAt(Math.floor(now.getTime() / 1000) - 60)
      .setExpirationTime((changes.exp as number) ?? Math.floor(now.getTime() / 1000) + 3600)
      .sign(privateKey);
  return { keys, token };
}
