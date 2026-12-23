// The consent page's logic. config.js (written by build.ts) sets window.PLUSPLUS; supabase.js is
// supabase-js's own bundle, served from this origin. Every value from the request or the account
// goes into the page through textContent, never as HTML.
const { url, publishableKey, appleSignIn } = window.PLUSPLUS;
const client = window.supabase.createClient(url, publishableKey);
const id = new URLSearchParams(location.search).get("authorization_id");
const $ = (name) => document.getElementById(name);
const show = (title, detail = "") => {
  $("title").textContent = title;
  $("detail").textContent = detail;
};
const only = (name) => {
  for (const one of ["email", "code", "request"]) $(one).hidden = one !== name;
};

// What each OpenID scope lets the app see, in plain words. The workouts themselves are not a
// scope: the database's rules decide those, read only.
const SCOPES = {
  openid: "Confirm that it's you",
  email: "See your email address",
  profile: "See your name and profile picture",
  phone: "See your phone number",
};

function signIn() {
  show("Sign in to PlusPlus", "to connect an AI app to your training.");
  only("email");
  $("apple").hidden = !appleSignIn;
  // Each sign-in returns here, to this same address, authorization_id and all.
  $("apple").onclick = () =>
    client.auth.signInWithOAuth({ provider: "apple", options: { redirectTo: location.href } });
  $("email").onsubmit = async (event) => {
    event.preventDefault();
    const email = $("address").value.trim();
    const { error } = await client.auth.signInWithOtp({
      email,
      options: { emailRedirectTo: location.href },
    });
    if (error) return show("That didn't send", error.message);
    show("Check your email", `Type the code sent to ${email}, or open its link in this browser.`);
    only("code");
    $("code").onsubmit = async (event) => {
      event.preventDefault();
      const { error } = await client.auth.verifyOtp({ email, token: $("token").value.trim(), type: "email" });
      if (error) return show("That code didn't work", error.message);
      run();
    };
  };
}

async function run() {
  if (!id) return show("Nothing to connect", "Start from your AI app's connection settings.");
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
    const result = allow
      ? await client.auth.oauth.approveAuthorization(id)
      : await client.auth.oauth.denyAuthorization(id);
    if (result.error) return show("That didn't go through", "Start again from your AI app.");
    location.assign(result.data.redirect_url);
  };
  $("allow").onclick = () => decide(true);
  $("deny").onclick = () => decide(false);
}

run();
