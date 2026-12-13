// Společná tabulka časů Apex Blitz: Cloudflare Worker + D1. Statický web obsluhují assets.
const TRACKS = new Set(["canyon_run", "undersea_run", "neon_run"]);
const KEEP = 100;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};
const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...CORS },
  });

// Den závodu se počítá podle českého času (půlnoc v Praze), ať stupně vítězů odpovídají hráčovu „včera“.
const dayOf = (ms) => new Intl.DateTimeFormat("en-CA", {
  timeZone: "Europe/Prague", year: "numeric", month: "2-digit", day: "2-digit",
}).format(new Date(ms));
const shiftDay = (day, delta) => new Date(Date.parse(day + "T12:00:00Z") + delta * 86400000).toISOString().slice(0, 10);
// Duch jízdy: "<krok>:<base64 float32 [x,y,natočení,ujetá vzdálenost]*N>", krok = kolik fyzikálních tiků na snímek.
const GHOST_MAX = 150000;
const cleanGhost = (g) => (typeof g === "string" && g.length <= GHOST_MAX && /^\d{1,2}:[A-Za-z0-9+/]+={0,2}$/.test(g) ? g : null);

const cleanName = (n) => String(n || "").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, 14);
// Přezdívky jsou jedinečné mezi účty (bez ohledu na velikost písmen; "Pilot" je výchozí a smí ho mít kdokoli).
async function nameTaken(env, name, selfId) {
  if (name.toLowerCase() === "pilot") return false;
  const r = await env.DB.prepare("SELECT id FROM users WHERE name = ? COLLATE NOCASE AND id != ? LIMIT 1").bind(name, selfId || "").first();
  return !!r;
}
// Volná přezdívka: základ, jinak základ + číslo (Jan, Jan2, Jan3, ...).
async function uniqueName(env, base, selfId) {
  for (let i = 1; i < 1000; i++) {
    const cand = i === 1 ? base : base.slice(0, 14 - String(i).length) + i;
    if (!(await nameTaken(env, cand, selfId))) return cand;
  }
  return "Pilot" + randHex(2);
}
const randHex = (bytes) => [...crypto.getRandomValues(new Uint8Array(bytes))].map((b) => b.toString(16).padStart(2, "0")).join("");
const html = (msg) => new Response(
  `<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Apex Blitz</title>` +
  `<body style="font-family:sans-serif;background:#10141c;color:#fff;text-align:center;padding:15vh 1rem"><h1 style="color:#ff8a1f">Apex Blitz</h1><p style="font-size:1.3rem">${msg}</p>`,
  { headers: { "Content-Type": "text/html; charset=utf-8" } });

async function userFrom(req, env) {
  const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get("Authorization") || "");
  if (!m) return null;
  return await env.DB.prepare(
    "SELECT u.id, u.email, u.name, u.profile FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ?"
  ).bind(m[1]).first();
}

// Ověří Google ID token (tokeninfo), založí/aktualizuje uživatele a vydá relaci. Vrací token relace nebo null.
async function sessionFromIdToken(idToken, env) {
  const ir = await fetch("https://oauth2.googleapis.com/tokeninfo?id_token=" + encodeURIComponent(idToken));
  const info = await ir.json();
  if (!ir.ok || info.aud !== env.GOOGLE_CLIENT_ID || !info.sub) return null;
  const now = Math.floor(Date.now() / 1000);
  const name = await uniqueName(env, cleanName(info.given_name || info.name || String(info.email).split("@")[0]) || "Pilot", info.sub);
  await env.DB.prepare("INSERT INTO users (id, email, name, created_ts) VALUES (?,?,?,?) ON CONFLICT(id) DO UPDATE SET email = excluded.email")
    .bind(info.sub, info.email || "", name, now).run();
  const token = randHex(32);
  await env.DB.prepare("INSERT INTO sessions (token, user_id, created_ts) VALUES (?,?,?)").bind(token, info.sub, now).run();
  return token;
}

async function handleAuth(req, env, url) {
  const redirect = `${url.origin}/auth/callback`;
  if (url.pathname === "/auth/login") {
    const state = url.searchParams.get("state") || "";
    if (!/^[0-9a-f]{32}$/.test(state)) return html("Neplatný požadavek.");
    await env.DB.prepare("DELETE FROM login_codes WHERE created_ts < ?").bind(Math.floor(Date.now() / 1000) - 900).run();
    await env.DB.prepare("INSERT OR REPLACE INTO login_codes (state, token, created_ts) VALUES (?, NULL, ?)")
      .bind(state, Math.floor(Date.now() / 1000)).run();
    const g = new URL("https://accounts.google.com/o/oauth2/v2/auth");
    g.search = new URLSearchParams({
      client_id: env.GOOGLE_CLIENT_ID, redirect_uri: redirect, response_type: "code",
      scope: "openid email profile", state, prompt: "select_account",
    });
    return Response.redirect(g.toString(), 302);
  }
  if (url.pathname === "/auth/callback") {
    const state = url.searchParams.get("state") || "";
    const code = url.searchParams.get("code");
    const row = await env.DB.prepare("SELECT state FROM login_codes WHERE state = ? AND token IS NULL").bind(state).first();
    if (!row || !code) return html("Přihlášení se nezdařilo nebo vypršelo. Zkuste to znovu ve hře.");
    const tr = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        code, client_id: env.GOOGLE_CLIENT_ID, client_secret: env.GOOGLE_CLIENT_SECRET,
        redirect_uri: redirect, grant_type: "authorization_code",
      }),
    });
    const tok = await tr.json();
    if (!tr.ok || !tok.id_token) return html("Google přihlášení odmítl.");
    const token = await sessionFromIdToken(tok.id_token, env);
    if (!token) return html("Neplatný přihlašovací token.");
    await env.DB.prepare("UPDATE login_codes SET token = ? WHERE state = ?").bind(token, state).run();
    return html("Hotovo, jste přihlášeni. Můžete se vrátit do hry.");
  }
  return new Response("Not found", { status: 404 });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname.startsWith("/auth/")) return handleAuth(req, env, url);
    if (url.pathname === "/api/auth/config" && req.method === "GET") {
      // ID webového klienta (veřejný údaj) potřebuje Android k vyžádání ID tokenu pro tento server.
      return json({ client_id: env.GOOGLE_CLIENT_ID });
    }
    if (url.pathname === "/api/auth/google" && req.method === "POST") {
      // Přihlášení přímo z telefonu: hra pošle Google ID token z Credential Manageru.
      let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
      if (typeof b.id_token !== "string" || b.id_token.length > 4096) return json({ error: "invalid" }, 400);
      const token = await sessionFromIdToken(b.id_token, env);
      if (!token) return json({ error: "token" }, 401);
      const u = await userFrom(new Request(url, { headers: { Authorization: "Bearer " + token } }), env);
      return json({ token, user: u });
    }
    if (url.pathname === "/api/auth/poll" && req.method === "GET") {
      const state = url.searchParams.get("state") || "";
      const r = await env.DB.prepare("SELECT token FROM login_codes WHERE state = ?").bind(state).first();
      if (!r || !r.token) return json({ pending: true });
      await env.DB.prepare("DELETE FROM login_codes WHERE state = ?").bind(state).run();
      const u = await userFrom(new Request(url, { headers: { Authorization: "Bearer " + r.token } }), env);
      return json({ token: r.token, user: u });
    }
    if (url.pathname === "/api/me") {
      if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
      const u = await userFrom(req, env);
      if (!u) return json({ error: "auth" }, 401);
      if (req.method === "POST") {
        let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
        const name = cleanName(b.name);
        const taken = name ? await nameTaken(env, name, u.id) : false;
        if (name && !taken) await env.DB.prepare("UPDATE users SET name = ? WHERE id = ?").bind(name, u.id).run();
        let profile = u.profile;
        if (typeof b.profile === "string" && b.profile.length < 300) {
          try {
            const pr = JSON.parse(b.profile);
            if (["p", "s", "h"].every((k) => /^[0-9a-fA-F]{6}$/.test(pr[k]))) {
              profile = JSON.stringify({ p: pr.p, s: pr.s, h: pr.h });
              await env.DB.prepare("UPDATE users SET profile = ? WHERE id = ?").bind(profile, u.id).run();
            }
          } catch {}
        }
        // Obsazená přezdívka: profil se uložil, jméno zůstává původní a hra to hráči oznámí.
        if (taken) return json({ error: "name_taken", user: { ...u, profile } }, 409);
        return json({ user: { ...u, name: name || u.name, profile } });
      }
      return json({ user: u });
    }
    if (url.pathname === "/api/logout" && req.method === "POST") {
      const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get("Authorization") || "");
      if (m) await env.DB.prepare("DELETE FROM sessions WHERE token = ?").bind(m[1]).run();
      return json({ ok: true });
    }
    if (url.pathname === "/api/podium" && req.method === "GET") {
      // Tři nejlepší piloti předchozího závodního dne.
      const track = url.searchParams.get("track") || "";
      if (!TRACKS.has(track)) return json({ error: "track" }, 400);
      const day = shiftDay(dayOf(Date.now()), -1);
      const { results } = await env.DB.prepare(
        "SELECT name, time, color FROM daily WHERE day = ? AND track = ? ORDER BY time ASC LIMIT 3"
      ).bind(day, track).all();
      const players = await env.DB.prepare("SELECT COUNT(*) AS n FROM daily WHERE day = ? AND track = ?").bind(day, track).first("n");
      return json({ day, rows: results, players });
    }
    if (url.pathname === "/api/ghost" && req.method === "GET") {
      // kind=yesterday: nejrychlejší duch včerejšího dne; kind=record: nejrychlejší duch vůbec.
      const track = url.searchParams.get("track") || "";
      if (!TRACKS.has(track)) return json({ error: "track" }, 400);
      const kind = url.searchParams.get("kind") === "record" ? "record" : "yesterday";
      const row = kind === "record"
        ? await env.DB.prepare("SELECT name, time, color, ghost FROM record_ghost WHERE track = ?").bind(track).first()
        : await env.DB.prepare(
            "SELECT name, time, color, ghost FROM daily WHERE day = ? AND track = ? AND ghost IS NOT NULL ORDER BY time ASC LIMIT 1"
          ).bind(shiftDay(dayOf(Date.now()), -1), track).first();
      return json(row ? { kind, ...row } : { kind, ghost: null });
    }
    if (url.pathname !== "/api/times") return new Response("Apex Blitz API", { status: 404 });
    if (req.method === "OPTIONS") return new Response(null, { headers: CORS });

    if (req.method === "GET") {
      const track = url.searchParams.get("track") || "";
      if (!TRACKS.has(track)) return json({ error: "track" }, 400);
      const limit = Math.min(parseInt(url.searchParams.get("limit") || "10", 10) || 10, 50);
      if (url.searchParams.get("season")) {
        // Sezóna = kalendářní měsíc (Praha); nejlepší čas každého hráče.
        const season = dayOf(Date.now()).slice(0, 7);
        const { results } = await env.DB.prepare(
          "SELECT name, time, color, date, ts FROM season WHERE season = ? AND track = ? ORDER BY time ASC LIMIT ?"
        ).bind(season, track, limit).all();
        const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM season WHERE season = ? AND track = ?").bind(season, track).first("n");
        return json({ rows: results, total, season });
      }
      const { results } = await env.DB.prepare(
        "SELECT name, time, color, date, ts FROM times WHERE track = ? ORDER BY time ASC LIMIT ?"
      ).bind(track, limit).all();
      const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM times WHERE track = ?").bind(track).first("n");
      return json({ rows: results, total });
    }

    if (req.method === "POST") {
      let b;
      try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
      const track = String(b.track || "");
      const time = Number(b.time);
      const user = await userFrom(req, env);
      const name = (user ? user.name : cleanName(b.name)) || "Pilot";
      const color = /^[0-9a-fA-F]{6}$/.test(String(b.color || "")) ? String(b.color).toLowerCase() : "e10600";
      const date = String(b.date || "").slice(0, 16);
      if (!TRACKS.has(track) || !Number.isFinite(time) || time < 1 || time > 3600) return json({ error: "invalid" }, 400);
      if (!user && await nameTaken(env, name, "")) return json({ error: "name_taken" }, 409);
      const ts = Math.floor(Date.now() / 1000);
      await env.DB.prepare("INSERT INTO times (track, name, time, color, date, ts, user_id) VALUES (?,?,?,?,?,?,?)")
        .bind(track, name, time, color, date, ts, user ? user.id : null).run();
      await env.DB.prepare(
        "DELETE FROM times WHERE track = ? AND id NOT IN (SELECT id FROM times WHERE track = ? ORDER BY time ASC LIMIT ?)"
      ).bind(track, track, KEEP).run();
      const rank = await env.DB.prepare("SELECT COUNT(*) AS n FROM times WHERE track = ? AND time < ?").bind(track, time).first("n");

      // Denní tabulka: nejlepší čas hráče za závodní den (+ duch jízdy). Slouží pro stupně vítězů z předchozího dne.
      const today = dayOf(Date.now());
      const pkey = user ? "u:" + user.id : "n:" + name.toLowerCase();
      const ghost = cleanGhost(b.ghost);
      await env.DB.prepare(
        "INSERT INTO daily (day, track, pkey, name, time, color, ts, ghost) VALUES (?,?,?,?,?,?,?,?) " +
        "ON CONFLICT(day, track, pkey) DO UPDATE SET name = excluded.name, time = excluded.time, " +
        "color = excluded.color, ts = excluded.ts, ghost = excluded.ghost WHERE excluded.time < daily.time"
      ).bind(today, track, pkey, name, time, color, ts, ghost).run();
      await env.DB.prepare(
        "INSERT INTO season (season, track, pkey, name, time, color, date, ts) VALUES (?,?,?,?,?,?,?,?) " +
        "ON CONFLICT(season, track, pkey) DO UPDATE SET name = excluded.name, time = excluded.time, " +
        "color = excluded.color, date = excluded.date, ts = excluded.ts WHERE excluded.time < season.time"
      ).bind(today.slice(0, 7), track, pkey, name, time, color, date, ts).run();
      await env.DB.prepare("DELETE FROM daily WHERE day < ?").bind(shiftDay(today, -8)).run();
      if (ghost) {
        await env.DB.prepare(
          "INSERT INTO record_ghost (track, name, time, color, ghost) VALUES (?,?,?,?,?) " +
          "ON CONFLICT(track) DO UPDATE SET name = excluded.name, time = excluded.time, " +
          "color = excluded.color, ghost = excluded.ghost WHERE excluded.time < record_ghost.time"
        ).bind(track, name, time, color, ghost).run();
      }
      return json({ rank });
    }
    return json({ error: "method" }, 405);
  },
};
