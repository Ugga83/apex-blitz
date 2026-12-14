// Push notifikace přes Firebase Cloud Messaging (HTTP v1). Secret FCM_SERVICE_ACCOUNT = JSON klíč služebního účtu
// Firebase projektu (wrangler secret put FCM_SERVICE_ACCOUNT). Bez něj se push tiše přeskočí.
const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
let cached = { token: "", exp: 0 };

const b64url = (buf) => {
  const bytes = buf instanceof ArrayBuffer ? new Uint8Array(buf) : new TextEncoder().encode(buf);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function accessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  if (cached.token && cached.exp > now + 60) return cached.token;
  const pem = sa.private_key.replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({ iss: sa.client_email, scope: SCOPE, aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600 }));
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(head + "." + claim));
  const jwt = head + "." + claim + "." + b64url(sig);
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: "grant_type=" + encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer") + "&assertion=" + jwt,
  });
  const d = await r.json();
  if (!d.access_token) throw new Error("fcm_auth");
  cached = { token: d.access_token, exp: now + (d.expires_in || 3600) };
  return cached.token;
}

// Uloží token zařízení k účtu (jeden token = jeden telefon; přepíše se, pokud se na něm přihlásí jiný účet).
export async function registerToken(env, userId, token) {
  if (typeof token !== "string" || token.length < 20 || token.length > 400) return false;
  const ts = Math.floor(Date.now() / 1000);
  await env.DB.prepare(
    "INSERT INTO push_tokens (token, user_id, ts) VALUES (?,?,?) ON CONFLICT(token) DO UPDATE SET user_id = excluded.user_id, ts = excluded.ts"
  ).bind(token, userId, ts).run();
  // Víc než 5 zařízení na účet nedává smysl: nejstarší se smažou.
  await env.DB.prepare(
    "DELETE FROM push_tokens WHERE user_id = ?1 AND token NOT IN (SELECT token FROM push_tokens WHERE user_id = ?1 ORDER BY ts DESC LIMIT 5)"
  ).bind(userId).run();
  return true;
}

export async function unregisterTokens(env, userId, token) {
  if (token) await env.DB.prepare("DELETE FROM push_tokens WHERE token = ? AND user_id = ?").bind(token, userId).run();
}

// Pošle oznámení všem zařízením hráče. `key` omezuje četnost (stejný klíč nejvýš jednou za `gap` sekund).
export async function sendPush(env, userId, title, body, key = "", gap = 0) {
  if (!env.FCM_SERVICE_ACCOUNT) return;
  try {
    const now = Math.floor(Date.now() / 1000);
    if (key) {
      const last = await env.DB.prepare("SELECT ts FROM push_log WHERE user_id = ? AND k = ?").bind(userId, key).first("ts");
      if (last && now - last < gap) return;
      await env.DB.prepare(
        "INSERT INTO push_log (user_id, k, ts) VALUES (?,?,?) ON CONFLICT(user_id, k) DO UPDATE SET ts = excluded.ts"
      ).bind(userId, key, now).run();
    }
    const { results } = await env.DB.prepare("SELECT token FROM push_tokens WHERE user_id = ?").bind(userId).all();
    if (!results.length) return;
    const sa = JSON.parse(env.FCM_SERVICE_ACCOUNT);
    const at = await accessToken(sa);
    for (const { token } of results) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: "Bearer " + at, "Content-Type": "application/json" },
        body: JSON.stringify({ message: { token, notification: { title, body }, android: { priority: "HIGH" } } }),
      });
      if (r.status === 404 || r.status === 400) {
        const t = await r.text();
        if (t.includes("UNREGISTERED") || t.includes("INVALID_ARGUMENT")) {
          await env.DB.prepare("DELETE FROM push_tokens WHERE token = ?").bind(token).run();
        }
      }
    }
    await env.DB.prepare("DELETE FROM push_log WHERE ts < ?").bind(now - 7 * 86400).run();
  } catch (e) {
    console.log("push failed", String(e));
  }
}
