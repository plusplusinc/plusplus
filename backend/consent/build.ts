// Builds the consent page into consent/dist/ as static files for Cloudflare Workers: the page,
// supabase-js's own bundle beside it (no CDN), config.js with the project's public settings, and
// _headers forbidding framing with a content security policy that allows only this origin and
// the project. Run: SUPABASE_URL=… SUPABASE_PUBLISHABLE_KEY=… node consent/build.ts
// Set APPLE_SIGN_IN=true to offer Sign in with Apple, once the Apple provider is set up.
import { cpSync, mkdirSync, rmSync, writeFileSync } from "node:fs";

const url = process.env.SUPABASE_URL;
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY;
if (!url || !publishableKey || !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url)) {
  console.error("Set SUPABASE_URL (https://<ref>.supabase.co) and SUPABASE_PUBLISHABLE_KEY, then run again.");
  process.exit(64);
}
const appleSignIn = process.env.APPLE_SIGN_IN === "true";

const here = new URL(".", import.meta.url);
const dist = new URL("dist/", here);
const page = new URL("oauth/consent/", dist);
rmSync(dist, { recursive: true, force: true });
mkdirSync(page, { recursive: true });
cpSync(new URL("public/", here), dist, { recursive: true });
cpSync(new URL("../node_modules/@supabase/supabase-js/dist/umd/supabase.js", here), new URL("supabase.js", page));
writeFileSync(
  new URL("config.js", page),
  `window.PLUSPLUS = ${JSON.stringify({ url, publishableKey, appleSignIn })};\n`,
);

const policy = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  `connect-src ${url}`,
  "img-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");
writeFileSync(
  new URL("_headers", dist),
  `/*\n  Content-Security-Policy: ${policy}\n  X-Frame-Options: DENY\n  X-Content-Type-Options: nosniff\n` +
    `  Referrer-Policy: no-referrer\n  Cache-Control: no-store\n`,
);
console.log(`Built ${new URL(".", dist).pathname}${appleSignIn ? " with Sign in with Apple" : ""}.`);
