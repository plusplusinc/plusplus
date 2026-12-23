// The consent page's logic. config.js (written by build.ts) sets window.PLUSPLUS; supabase.js is
// supabase-js's own bundle, served from this origin. Every value from the request or the account
// goes into the page through textContent, never as HTML.
const { url, publishableKey, appleSignIn } = window.PLUSPLUS;
// PKCE, so an emailed link signs in only the browser that asked for it, and no token is put in
// the address.
const client = window.supabase.createClient(url, publishableKey, { auth: { flowType: "pkce" } });
const id = new URLSearchParams(location.search).get("authorization_id");
// Where each sign-in returns: this page with the request and nothing else, so a failed link's
// error doesn't follow the next try.
const back = `${location.origin}${location.pathname}?authorization_id=${encodeURIComponent(id ?? "")}`;
// A sign-in link that failed (used, or expired) comes back with an error in the address.
const failed = /(^|[?#&])error=/.test(location.search + location.hash);
const $ = (name) => document.getElementById(name);
const show = (title, detail = "") => {
  $("title").textContent = title;
  $("detail").textContent = detail;
};
const only = (name) => {
  for (const one of ["email", "request"]) $(one).hidden = one !== name;
};

// What each scope lets the app do, in plain words. The workouts themselves are not a scope: the
// database's rules decide those, read only.
const SCOPES = {
  openid: "Know which PlusPlus account it is",
  email: "See your email address",
  profile: "See your name and profile picture",
  phone: "See your phone number, if your account has one",
  offline_access: "Stay connected without asking you again, until you remove it",
};

function signIn(detail = "to connect an AI app to your training.") {
  show("Sign in to PlusPlus", detail);
  only("email");
  $("apple").hidden = !appleSignIn;
  $("apple").onclick = () => client.auth.signInWithOAuth({ provider: "apple", options: { redirectTo: back } });
  $("email").onsubmit = async (event) => {
    event.preventDefault();
    const email = $("address").value.trim();
    const { error } = await client.auth.signInWithOtp({ email, options: { emailRedirectTo: back } });
    if (error) return show("That didn't send", error.message);
    show("Check your email", `Open the link sent to ${email} in this same browser to continue.`);
    only();
  };
}

async function run() {
  if (!id) return show("Nothing to connect", "Start from your AI app's connection settings.");
  if (failed) return signIn("That sign-in link has expired or was already used. Send another.");
  const { data: { session } } = await client.auth.getSession();
  if (!session) return signIn();
  const { data, error } = await client.auth.oauth.getAuthorizationDetails(id);
  if (error) return show("This link has expired", "Start again from your AI app.");
  if (data.redirect_url) return location.assign(data.redirect_url);

  const app = data.client?.name || data.client?.client_name || "An unnamed app";
  let host = "an address that isn't valid";
  try {
    host = new URL(data.redirect_uri).host;
  } catch {}
  show("Connect an AI app?", "It will read your saved workouts and the workouts you've done. It can't change anything.");
  $("app").textContent = app;
  $("host").textContent = host;
  $("account").textContent = session.user.email ?? session.user.id;
  const list = $("scopes");
  list.replaceChildren();
  for (const scope of (data.scope ?? "").split(" ").filter(Boolean)) {
    const item = document.createElement("li");
    item.textContent = SCOPES[scope] ?? `Use "${scope}"`;
    list.append(item);
  }
  const workouts = document.createElement("li");
  workouts.textContent = "Read your workouts, read only";
  list.append(workouts);
  only("request");

  const decide = async (allow) => {
    // The page redirects itself, once; left on, the library would too.
    const options = { skipBrowserRedirect: true };
    const result = allow
      ? await client.auth.oauth.approveAuthorization(id, options)
      : await client.auth.oauth.denyAuthorization(id, options);
    if (result.error) return show("That didn't go through", "Start again from your AI app.");
    location.assign(result.data.redirect_url);
  };
  $("allow").onclick = () => decide(true);
  $("deny").onclick = () => decide(false);
}

run();
