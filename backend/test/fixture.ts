// The test world: the migration in PGlite with the seed loaded, and tokens like Supabase Auth's,
// signed by a key the tests hold.
import type { PGlite } from "@electric-sql/pglite";
import { createLocalJWKSet, exportJWK, generateKeyPair, type JWTPayload, SignJWT } from "jose";
import { openTestDatabase } from "./db.ts";
import { seedRecords, seedTimeZones } from "./seed.ts";

export const personA = "0a000000-0000-4000-8000-00000000000a";
export const personB = "0b000000-0000-4000-8000-00000000000b";
/** Has records of their own and no access record. */
export const personC = "0c000000-0000-4000-8000-00000000000c";
export const issuer = "https://test-project.supabase.co/auth/v1";
/** The AI app's OAuth client, and each person's live session with it. */
export const aiClient = "c1000000-0000-4000-8000-0000000000c1";
export const sessionOf = (person: string) => `5e${person.slice(2)}`;
/** An AI app's claims as the database API sees them, with the person's live session. */
export const aiAppClaims = (sub: string) => ({
  role: "authenticated",
  sub,
  client_id: aiClient,
  session_id: sessionOf(sub),
});
/** A Tuesday afternoon, the day after the seed's last workout. */
export const now = new Date("2026-12-22T15:00:00Z");

export async function seededDatabase(): Promise<PGlite> {
  const db = await openTestDatabase();
  await db.query("insert into auth.users values ($1), ($2), ($3)", [personA, personB, personC]);
  await db.query("insert into auth.oauth_clients values ($1, 'An AI app')", [aiClient]);
  for (const person of [personA, personB, personC]) {
    await db.query("insert into auth.sessions (id, user_id, oauth_client_id) values ($1, $2, $3)", [
      sessionOf(person),
      person,
      aiClient,
    ]);
  }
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
  for (const { owner, timeZone } of seedTimeZones(personA, personB)) {
    await db.query("insert into public.account_settings (owner, time_zone) values ($1, $2)", [owner, timeZone]);
  }
  await db.query("insert into public.ai_access (owner, allowed) values ($1, true), ($2, true)", [personA, personB]);
  return db;
}

/**
 * A key and tokens signed with it. A token is as Supabase's OAuth server issues one to an AI app,
 * the access token hook's audience included (`resource`), with `changes` applied.
 */
export async function signer(resource: string) {
  const { privateKey, publicKey } = await generateKeyPair("ES256");
  const jwk = { ...(await exportJWK(publicKey)), kid: "test", alg: "ES256" };
  const keys = createLocalJWKSet({ keys: [jwk] });
  const token = (sub: string, changes: JWTPayload = {}) =>
    new SignJWT({
      ...aiAppClaims(sub),
      aud: ["authenticated", resource],
      iss: issuer,
      exp: Math.floor(now.getTime() / 1000) + 3600,
      ...changes,
    })
      .setProtectedHeader({ alg: "ES256", kid: "test" })
      .setSubject(sub)
      .setIssuedAt(Math.floor(now.getTime() / 1000) - 60)
      .sign(privateKey);
  return { keys, token };
}
