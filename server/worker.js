import { handleTournament, tournamentReminders } from "./tournament.js";
import { handleFriends } from "./friends.js";
import { registerToken, unregisterTokens, sendPush } from "./push.js";
import { WEEKLY_LEN } from "./track_len.js";
import { seasonOfDay, seasonKey, seasonNumOfKey, weeklyOf, computeBoard, tierOf, medalCuts, liveMedal, computeTrackMedals, MIN_TRACKS_FOR_TIER, WEEKLY_MIN_LEN } from "./season.js";
// Společná tabulka časů Apex Blitz: Cloudflare Worker + D1. Statický web obsluhují assets.
const TRACKS = new Set(["canyon_run", "undersea_run", "neon_run", "frost_run", "skybridge_run", "jungle_run", "orbital_run", "grid_run"]);
const KEEP = 100;
// Denní výzva: trať a modifikátor plynou z čísla dne (stejný vzorec má klient, viz Challenge v hře).
const CH_TRACKS = ["canyon_run", "undersea_run", "neon_run"];
const CH_MODS = ["turbo", "no_nitro", "slippery", "clean"];
const dayNum = (day) => Math.floor(Date.parse(day + "T00:00:00Z") / 86400000);
const challengeOf = (day) => {
  const n = dayNum(day);
  return { track: CH_TRACKS[n % CH_TRACKS.length], mod: CH_MODS[Math.floor(n / CH_TRACKS.length) % CH_MODS.length] };
};
// Délky tratí (px, 10 px = 1 m) a nejvyšší věrohodná rychlost (px/s, i s nitrem) pro kontrolu času.
const TRACK_LEN = { canyon_run: 22000, undersea_run: 26000, neon_run: 24000, frost_run: 24000, skybridge_run: 28881, jungle_run: 30181, orbital_run: 27220, grid_run: 30601 };
const MAX_V = 1500;
// Týdenní sezóna (číslo z data v Praze) a platnost tratě: klasická, nebo týdenní trať právě běžící sezóny.
const currentSeason = () => seasonOfDay(dayNum(dayOf(Date.now())));
const isTrack = (t) => TRACKS.has(t) || (() => { const w = weeklyOf(t); return !!w && w.season === currentSeason(); })();
const TICKS = 60;
// Ověření jízdy: čas nesmí být rychlejší než fyzikální strop; je-li přiložen duch, musí sedět délka, dráha i rychlosti.
function checkRun(track, time, ghost) {
  // Týdenní trať: přesná délka z tabulky (sezóny 1–400; 3 % rezerva na zaokrouhlení), jinak spodní odhad.
  const w = TRACK_LEN[track] ? null : weeklyOf(track);
  const wl = w && w.season <= 400 ? WEEKLY_LEN[(w.season - 1) * 7 + w.index] : 0;
  const len = TRACK_LEN[track] ?? (wl > 0 ? wl * 0.97 : WEEKLY_MIN_LEN);
  if (time < len / MAX_V) return "too_fast";
  if (!ghost) return null;
  const sep = ghost.indexOf(":");
  const stride = parseInt(ghost.slice(0, sep), 10);
  let bytes;
  try { bytes = Uint8Array.from(atob(ghost.slice(sep + 1)), (c) => c.charCodeAt(0)); } catch { return "ghost"; }
  if (!(stride >= 1) || bytes.length < 32 || bytes.length % 16 !== 0) return "ghost";
  const f = new Float32Array(bytes.buffer, 0, bytes.length / 4);
  const n = f.length / 4;
  const dtFrame = stride / TICKS;
  let prevP = f[3];
  for (let k = 1; k < n; k++) {
    const dt = k === n - 1 ? Math.max(dtFrame * 0.05, dtFrame) : dtFrame; // poslední snímek může být kratší
    const x = f[k * 4], y = f[k * 4 + 1], pr = f[k * 4 + 3];
    if (![x, y, pr].every(Number.isFinite)) return "ghost";
    const dp = pr - prevP;
    if (dp < -50 || dp > MAX_V * dt * 1.1) return "ghost_speed";
    const dx = x - f[(k - 1) * 4], dy = y - f[(k - 1) * 4 + 1];
    if (Math.hypot(dx, dy) > MAX_V * dt * 1.2) return "ghost_speed";
    prevP = pr;
  }
  const dur = (n - 1) * dtFrame;
  if (dur < time - Math.max(2, time * 0.04) - dtFrame || dur > time + Math.max(2, time * 0.04) + dtFrame) return "ghost_time";
  if (f[(n - 1) * 4 + 3] < len * 0.96 || f[3] > len * 0.02) return "ghost_dist";
  return null;
}
// Čas, který by se dostal do první trojky tabulky a zároveň zlepšuje hráčův vlastní nejlepší čas, musí mít ducha
// (klient ho posílá u každého osobního zlepšení). Bez něj by šel ověřit jen strop rychlosti.
async function ghostRequired(env, track, time, pkey, name) {
  const wk = weeklyOf(track);
  if (wk) {
    const sk = seasonKey(wk.season);
    const { results } = await env.DB.prepare("SELECT pkey, time FROM season WHERE season = ? AND track = ? ORDER BY time ASC LIMIT 3").bind(sk, track).all();
    const cut = results.length < 3 ? Infinity : results[2].time;
    const own = await env.DB.prepare("SELECT time FROM season WHERE season = ? AND track = ? AND pkey = ?").bind(sk, track, pkey).first("time");
    return time < cut && (own == null || time < own);
  }
  const { results } = await env.DB.prepare("SELECT time FROM times WHERE track = ? ORDER BY time ASC LIMIT 3").bind(track).all();
  const cut = results.length < 3 ? Infinity : results[2].time;
  const own = await env.DB.prepare("SELECT MIN(time) AS t FROM times WHERE track = ? AND name = ?").bind(track, name).first("t");
  return time < cut && (own == null || time < own);
}
// Počítadlo her je bez účtu, proto aspoň nahrubo omezené: jedno rozjetí trati z jedné adresy za 20 s, 120 za hodinu.
// Paměť izolátu Workeru, takže jde o pojistku proti skriptům, ne o přesné počítání.
const playSeen = new Map();
function playAllowed(ip, track, now) {
  if (playSeen.size > 5000) playSeen.clear();
  const last = playSeen.get(ip + "|" + track) || 0;
  if (now - last < 20000) return false;
  playSeen.set(ip + "|" + track, now);
  const hk = ip + "|h";
  const h = playSeen.get(hk) || { start: now, n: 0 };
  if (now - h.start > 3600000) { h.start = now; h.n = 0; }
  h.n++;
  playSeen.set(hk, h);
  return h.n <= 120;
}
// Uzavře výsledky skončených sezón (jednou, líně): pořadí podle průměru bodů, uloží se do season_results.
async function finalizeSeasons(env, cur) {
  const { results: todo } = await env.DB.prepare(
    "SELECT DISTINCT season FROM season WHERE season LIKE 'W%' AND season < ? AND season NOT IN (SELECT DISTINCT season FROM season_results)"
  ).bind(seasonKey(cur)).all();
  for (const t of todo) {
    const { results } = await env.DB.prepare(
      "SELECT track, pkey, name, time FROM season WHERE season = ? ORDER BY time ASC LIMIT 20000"
    ).bind(t.season).all();
    const board = computeBoard(results);
    const stmts = board.map((r) => env.DB.prepare(
      "INSERT OR IGNORE INTO season_results (season, pkey, name, score, place, total, tracks) VALUES (?,?,?,?,?,?,?)"
    ).bind(t.season, r.pkey, r.name, r.score, r.place, board.length, r.tracks));
    for (let i = 0; i < stmts.length; i += 50) await env.DB.batch(stmts.slice(i, i + 50));
    // Konečné medaile TOP 3 na každé trati.
    const medals = computeTrackMedals(results).map((m) => env.DB.prepare(
      "INSERT OR IGNORE INTO track_medals (season, track, pkey, name, place, total, time) VALUES (?,?,?,?,?,?,?)"
    ).bind(t.season, weeklyOf(m.track) ? weeklyOf(m.track).index : 0, m.pkey, m.name, m.place, m.total, m.time));
    for (let i = 0; i < medals.length; i += 50) await env.DB.batch(medals.slice(i, i + 50));
  }
}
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

// Push „někdo tě předjel“: hráči (s účtem), jejichž čas na týdenní trati leží mezi novým časem a předchozím časem
// předjíždějícího (při prvním čase jen nejbližší pomalejší). Nejvýš 3 oznámení, na tratě jednou za hodinu.
async function notifyBeaten(env, sk, track, pkey, name, time, prev, index) {
  try {
    const hi = prev == null ? 1e12 : prev;
    const { results } = await env.DB.prepare(
      "SELECT pkey FROM season WHERE season = ?1 AND track = ?2 AND pkey LIKE 'u:%' AND pkey != ?3 AND time > ?4 AND time < ?5 ORDER BY time ASC LIMIT ?6"
    ).bind(sk, track, pkey, time, hi, prev == null ? 1 : 3).all();
    for (const r of results) {
      await sendPush(env, r.pkey.slice(2), "Apex Blitz", `${name} tě předjel na trati ${index + 1} tohoto týdne.`, "beaten:" + track, 3600);
    }
  } catch (e) { console.log("beaten push failed", String(e)); }
}

async function userFrom(req, env) {
  const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get("Authorization") || "");
  if (!m) return null;
  const u = await env.DB.prepare(
    "SELECT u.id, u.email, u.name, u.profile, u.xp, u.public_id, u.name_changed_ts FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ?"
  ).bind(m[1]).first();
  if (u && !u.public_id) u.public_id = await assignPublicId(env, u.id);
  return u;
}

// Veřejné ID účtu "AB12-CD34": neměnné, slouží k přidání přátel (přezdívka se smí měnit).
async function assignPublicId(env, userId) {
  for (let i = 0; i < 20; i++) {
    const pid = randHex(2).toUpperCase() + "-" + randHex(2).toUpperCase();
    try {
      await env.DB.prepare("UPDATE users SET public_id = ? WHERE id = ? AND public_id IS NULL").bind(pid, userId).run();
      const r = await env.DB.prepare("SELECT public_id FROM users WHERE id = ?").bind(userId).first();
      if (r && r.public_id) return r.public_id;
    } catch { /* kolize unikátního indexu, zkusit jiné */ }
  }
  return null;
}

const NAME_COOLDOWN = 7 * 86400;
// Po změně přezdívky přepíše zobrazené jméno ve všech tabulkách (řádky se párují podle účtu, ne podle jména).
async function propagateName(env, userId, name) {
  const pk = "u:" + userId;
  const stmts = [
    env.DB.prepare("UPDATE times SET name = ? WHERE user_id = ?").bind(name, userId),
    ...["daily", "season", "challenge", "season_results", "track_medals"].map(
      (t) => env.DB.prepare(`UPDATE ${t} SET name = ? WHERE pkey = ?`).bind(name, pk)),
  ];
  for (const s of stmts) { try { await s.run(); } catch {} }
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
  await assignPublicId(env, info.sub);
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
  async fetch(req, env, ctx) {
    const url = new URL(req.url);
    const wait = (p) => ctx.waitUntil(p);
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
        let name = cleanName(b.name);
        const nowS = Math.floor(Date.now() / 1000);
        // Přezdívku jde změnit jednou za týden (první nastavení je zdarma).
        let cooldown = 0;
        if (name && name !== u.name && u.name_changed_ts && u.name_changed_ts + NAME_COOLDOWN > nowS) {
          cooldown = u.name_changed_ts + NAME_COOLDOWN;
          name = "";
        }
        const taken = name ? await nameTaken(env, name, u.id) : false;
        if (name && !taken && name !== u.name) {
          u.name_changed_ts = nowS;
          await env.DB.prepare("UPDATE users SET name = ?, name_changed_ts = ? WHERE id = ?").bind(name, nowS, u.id).run();
          await propagateName(env, u.id, name);
        }
        if (typeof b.stats === "string" && b.stats.length < 3000) {
          try { JSON.parse(b.stats); await env.DB.prepare("UPDATE users SET stats = ? WHERE id = ?").bind(b.stats, u.id).run(); } catch {}
        }
        let profile = u.profile;
        if (typeof b.profile === "string" && b.profile.length < 300) {
          try {
            const pr = JSON.parse(b.profile);
            if (["p", "s", "h"].every((k) => /^[0-9a-fA-F]{6}$/.test(pr[k]))) {
              const idx = (v) => (Number.isInteger(v) && v >= 0 && v < 20 ? v : 0);
              profile = JSON.stringify({ p: pr.p, s: pr.s, h: pr.h, f: idx(pr.f), n: idx(pr.n), b: idx(pr.b) });
              await env.DB.prepare("UPDATE users SET profile = ? WHERE id = ?").bind(profile, u.id).run();
            }
          } catch {}
        }
        // XP jen roste (bere se vyšší z obou stran).
        let xp = u.xp || 0;
        if (Number.isInteger(b.xp) && b.xp > xp && b.xp < 10000000) {
          xp = b.xp;
          await env.DB.prepare("UPDATE users SET xp = ? WHERE id = ?").bind(xp, u.id).run();
        }
        u.xp = xp;
        // Obsazená přezdívka: profil se uložil, jméno zůstává původní a hra to hráči oznámí.
        if (taken) return json({ error: "name_taken", user: { ...u, profile } }, 409);
        if (cooldown) return json({ error: "name_cooldown", next_ts: cooldown, user: { ...u, profile } }, 409);
        return json({ user: { ...u, name: name || u.name, profile } });
      }
      return json({ user: u });
    }
    if (url.pathname === "/api/logout" && req.method === "POST") {
      const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get("Authorization") || "");
      if (m) await env.DB.prepare("DELETE FROM sessions WHERE token = ?").bind(m[1]).run();
      return json({ ok: true });
    }
    if (url.pathname === "/api/challenge") {
      if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
      const day = dayOf(Date.now());
      const ch = challengeOf(day);
      if (req.method === "GET") {
        const { results } = await env.DB.prepare(
          "SELECT name, time, color, '' AS date FROM challenge WHERE day = ? ORDER BY time ASC LIMIT 50"
        ).bind(day).all();
        const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM challenge WHERE day = ?").bind(day).first("n");
        // Zbývající čas dne: půlnoc v Praze je buď 22:00 nebo 23:00 UTC předchozího dne.
        const nextDay = shiftDay(day, 1);
        const mid = [2, 1].map((h) => Date.parse(nextDay + "T00:00:00Z") - h * 3600000)
          .find((t) => dayOf(t) === nextDay && dayOf(t - 1000) === day) || Date.parse(nextDay + "T00:00:00Z") - 3600000;
        return json({ day, ...ch, rows: results, total, remaining: Math.max(Math.floor((mid - Date.now()) / 1000), 0) });
      }
      if (req.method === "POST") {
        let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
        const time = Number(b.time);
        if (!Number.isFinite(time) || time < 1 || time > 3600) return json({ error: "invalid" }, 400);
        if (b.day !== day || b.track !== ch.track || b.mod !== ch.mod) return json({ error: "stale", day, ...ch }, 409);
        const user = await userFrom(req, env);
        const name = (user ? user.name : cleanName(b.name)) || "Pilot";
        const color = /^[0-9a-fA-F]{6}$/.test(String(b.color || "")) ? String(b.color).toLowerCase() : "e10600";
        if (!user && await nameTaken(env, name, "")) return json({ error: "name_taken" }, 409);
        const pkey = user ? "u:" + user.id : "n:" + name.toLowerCase();
        const ts = Math.floor(Date.now() / 1000);
        await env.DB.prepare(
          "INSERT INTO challenge (day, pkey, name, time, color, ts) VALUES (?,?,?,?,?,?) " +
          "ON CONFLICT(day, pkey) DO UPDATE SET name = excluded.name, time = excluded.time, " +
          "color = excluded.color, ts = excluded.ts WHERE excluded.time < challenge.time"
        ).bind(day, pkey, name, time, color, ts).run();
        await env.DB.prepare("DELETE FROM challenge WHERE day < ?").bind(shiftDay(day, -30)).run();
        const rank = await env.DB.prepare("SELECT COUNT(*) AS n FROM challenge WHERE day = ? AND time < ?").bind(day, time).first("n");
        return json({ rank });
      }
      return json({ error: "method" }, 405);
    }
    if (url.pathname.startsWith("/api/friends")) {
      if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
      return handleFriends(req, env, url, { json, user: userFrom, wait, season: currentSeason });
    }
    if (url.pathname.startsWith("/api/tournament")) {
      return handleTournament(req, env, url, { json, user: userFrom, checkRun, cleanGhost, TRACKS, wait });
    }
    if (url.pathname === "/api/push/register" && req.method === "POST") {
      // Token zařízení pro push notifikace (Firebase Cloud Messaging); b.remove = odhlášení zařízení.
      const u = await userFrom(req, env);
      if (!u) return json({ error: "auth" }, 401);
      let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
      if (b.remove) { await unregisterTokens(env, u.id, String(b.token || "")); return json({ ok: true }); }
      return (await registerToken(env, u.id, b.token)) ? json({ ok: true }) : json({ error: "token" }, 400);
    }
    if (url.pathname === "/api/beaten" && req.method === "GET") {
      // Kdo tě od `since` (unix s) předjel v sezónní tabulce: rychlejší čas zapsaný po tvém.
      const u = await userFrom(req, env);
      if (!u) return json({ error: "auth" }, 401);
      const since = parseInt(url.searchParams.get("since") || "0", 10) || 0;
      const pkey = "u:" + u.id;
      const { results } = await env.DB.prepare(
        "SELECT s.track AS track, s.name AS name, s.time AS time, s.ts AS ts, me.time AS my_time " +
        "FROM season s JOIN season me ON me.season = s.season AND me.track = s.track AND me.pkey = ?1 " +
        "WHERE s.season = ?2 AND s.pkey != ?1 AND s.time < me.time AND s.ts > me.ts AND s.ts > ?3 " +
        "ORDER BY s.ts DESC LIMIT 30"
      ).bind(pkey, seasonKey(currentSeason()), since).all();
      const seen = new Set();
      const rows = results.filter((r) => (seen.has(r.track) ? false : seen.add(r.track)));
      return json({ rows });
    }
    if (url.pathname === "/api/badges" && req.method === "GET") {
      // Výsledky uplynulých sezón hráče (umístění podle průměru bodů ze 7 tratí) a odznak za ně.
      const u = await userFrom(req, env);
      if (!u) return json({ error: "auth" }, 401);
      await finalizeSeasons(env, currentSeason());
      const { results } = await env.DB.prepare(
        "SELECT season, place, total, score, tracks FROM season_results WHERE pkey = ? ORDER BY season DESC LIMIT 60"
      ).bind("u:" + u.id).all();
      const rows = results.map((r) => ({
        season: seasonNumOfKey(r.season), rank: r.place, total: r.total, score: Math.round(r.score * 10) / 10, tracks: r.tracks,
        tier: tierOf(r.place, r.total, r.tracks),
      }));
      const { results: ms } = await env.DB.prepare(
        "SELECT season, track, place, total, time FROM track_medals WHERE pkey = ? ORDER BY season DESC, track ASC LIMIT 400"
      ).bind("u:" + u.id).all();
      const medals = ms.map((m) => ({ season: seasonNumOfKey(m.season), track: m.track, place: m.place, total: m.total, time: m.time }));
      return json({ rows, medals });
    }
    if (url.pathname === "/api/hall" && req.method === "GET") {
      // Síň slávy: vítězové uplynulých týdnů (TOP 3 celé sezóny a vítěz každé trati), posledních 12 sezón.
      const cur = currentSeason();
      await finalizeSeasons(env, cur);
      const from = seasonKey(Math.max(cur - 12, 1));
      const { results: tops } = await env.DB.prepare(
        "SELECT season, name, score, place FROM season_results WHERE place <= 3 AND tracks >= ? AND season >= ? ORDER BY season DESC, place ASC LIMIT 120"
      ).bind(MIN_TRACKS_FOR_TIER, from).all();
      const { results: wins } = await env.DB.prepare(
        "SELECT season, track, name, time, total FROM track_medals WHERE place = 1 AND season >= ? ORDER BY season DESC, track ASC LIMIT 200"
      ).bind(from).all();
      const bySeason = new Map();
      const get = (k) => { if (!bySeason.has(k)) bySeason.set(k, { season: seasonNumOfKey(k), top: [], tracks: [] }); return bySeason.get(k); };
      for (const t of tops) get(t.season).top.push({ place: t.place, name: t.name, score: Math.round(t.score * 10) / 10 });
      for (const w of wins) {
        const e = get(w.season);
        if (!e.tracks.some((x) => x.index === w.track)) e.tracks.push({ index: w.track, name: w.name, time: w.time, total: w.total });
      }
      const seasons = [...bySeason.values()].sort((a, b) => b.season - a.season);
      return json({ seasons });
    }
    if (url.pathname === "/api/season/track" && req.method === "GET") {
      // Stav hráče na týdenní trati: počet hráčů, jeho pořadí, hranice průběžných medailí [bronz, stříbro, zlato] a jeho medaile.
      const track = String(url.searchParams.get("track") || "");
      const wk = weeklyOf(track);
      if (!wk || wk.season !== currentSeason()) return json({ error: "track" }, 400);
      const { results } = await env.DB.prepare(
        "SELECT pkey, time FROM season WHERE season = ? AND track = ? ORDER BY time ASC LIMIT 20000"
      ).bind(seasonKey(wk.season), track).all();
      const times = results.map((r) => r.time);
      const cuts = medalCuts(times);
      const u = await userFrom(req, env);
      const myKey = u ? "u:" + u.id : "n:" + cleanName(url.searchParams.get("name")).toLowerCase();
      const mine = results.find((r) => r.pkey === myKey);
      const rank = mine ? 1 + times.filter((x) => x < mine.time).length : 0;
      return json({ track, total: times.length, rank, time: mine ? mine.time : 0, cut: cuts.cut, medal: mine ? liveMedal(mine.time, cuts) : 0 });
    }
    if (url.pathname === "/api/season/board" && req.method === "GET") {
      // Průběžné pořadí aktuální sezóny: průměr bodů ze všech 7 tratí; `me` = řádek tazatele (token, nebo ?name=).
      const cur = currentSeason();
      const { results } = await env.DB.prepare(
        "SELECT track, pkey, name, time FROM season WHERE season = ? ORDER BY time ASC LIMIT 20000"
      ).bind(seasonKey(cur)).all();
      const board = computeBoard(results);
      const u = await userFrom(req, env);
      const myKey = u ? "u:" + u.id : "n:" + cleanName(url.searchParams.get("name")).toLowerCase();
      const row = (r) => ({ rank: r.place, name: r.name, score: Math.round(r.score * 10) / 10, tracks: r.tracks, me: r.pkey === myKey });
      const me = board.find((r) => r.pkey === myKey);
      return json({ season: cur, players: board.length, rows: board.slice(0, 20).map(row), me: me ? row(me) : null });
    }
    if (url.pathname === "/api/play" && req.method === "POST") {
      // Počítadlo her: trať se rozjela (podklad pro turnaje o nejhranější tratě).
      let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
      const track = String(b.track || "");
      if (!isTrack(track)) return json({ error: "track" }, 400);
      if (!playAllowed(req.headers.get("CF-Connecting-IP") || "?", track, Date.now())) return json({ ok: true, counted: false });
      await env.DB.prepare(
        "INSERT INTO track_plays (track, plays, finishes, last_ts) VALUES (?,1,0,?) " +
        "ON CONFLICT(track) DO UPDATE SET plays = plays + 1, last_ts = excluded.last_ts"
      ).bind(track, Math.floor(Date.now() / 1000)).run();
      return json({ ok: true });
    }
    if (url.pathname === "/api/plays" && req.method === "GET") {
      // Nejhranější tratě (počet rozjetí a dojetí).
      const limit = Math.min(parseInt(url.searchParams.get("limit") || "20", 10) || 20, 100);
      const { results } = await env.DB.prepare(
        "SELECT track, plays, finishes FROM track_plays ORDER BY plays DESC, finishes DESC LIMIT ?"
      ).bind(limit).all();
      return json({ rows: results });
    }
    if (url.pathname === "/api/podium" && req.method === "GET") {
      // Tři nejlepší piloti předchozího závodního dne.
      const track = url.searchParams.get("track") || "";
      if (!isTrack(track)) return json({ error: "track" }, 400);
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
      if (!isTrack(track)) return json({ error: "track" }, 400);
      const kind = url.searchParams.get("kind") === "record" ? "record" : "yesterday";
      let row = kind === "record"
        ? await env.DB.prepare("SELECT name, time, color, ghost FROM record_ghost WHERE track = ?").bind(track).first()
        : await env.DB.prepare(
            "SELECT name, time, color, ghost FROM daily WHERE day = ? AND track = ? AND ghost IS NOT NULL ORDER BY time ASC LIMIT 1"
          ).bind(shiftDay(dayOf(Date.now()), -1), track).first();
      if (row && kind === "record") {
        // Duch jen k nejlepšímu času z Hall of Fame; když rekord ducha nemá, nevracíme nic.
        const best = await env.DB.prepare("SELECT MIN(time) AS t FROM times WHERE track = ?").bind(track).first("t");
        if (best !== null && row.time > best + 0.0005) row = null;
      }
      return json(row ? { kind, ...row } : { kind, ghost: null });
    }
    if (url.pathname !== "/api/times") return new Response("Apex Blitz API", { status: 404 });
    if (req.method === "OPTIONS") return new Response(null, { headers: CORS });

    if (req.method === "GET") {
      const track = url.searchParams.get("track") || "";
      if (!isTrack(track)) return json({ error: "track" }, 400);
      const limit = Math.min(parseInt(url.searchParams.get("limit") || "10", 10) || 10, 50);
      if (url.searchParams.get("season")) {
        // Sezóna = týden (Praha), trať nese číslo své sezóny; klasická trať sezónu nemá, ukáže se jí celková tabulka.
        const wk = weeklyOf(track);
        if (!wk) {
          const { results } = await env.DB.prepare(
            "SELECT name, time, color, date, ts FROM times WHERE track = ? ORDER BY time ASC LIMIT ?"
          ).bind(track, limit).all();
          const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM times WHERE track = ?").bind(track).first("n");
          return json({ rows: results, total, season: "" });
        }
        const season = seasonKey(wk.season);
        const { results } = await env.DB.prepare(
          "SELECT name, time, color, date, ts FROM season_runs WHERE season = ? AND track = ? ORDER BY time ASC, ts ASC LIMIT ?"
        ).bind(season, track, limit).all();
        const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM season_runs WHERE season = ? AND track = ?").bind(season, track).first("n");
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
      if (!isTrack(track) || !Number.isFinite(time) || time < 1 || time > 3600) return json({ error: "invalid" }, 400);
      if (!user && await nameTaken(env, name, "")) return json({ error: "name_taken" }, 409);
      const ghost = cleanGhost(b.ghost);
      const bad = checkRun(track, time, ghost);
      if (bad) return json({ error: "rejected", reason: bad }, 422);
      if (!ghost && await ghostRequired(env, track, time, user ? "u:" + user.id : "n:" + name.toLowerCase(), name)) {
        return json({ error: "rejected", reason: "ghost_required" }, 422);
      }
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
      await env.DB.prepare(
        "INSERT INTO daily (day, track, pkey, name, time, color, ts, ghost) VALUES (?,?,?,?,?,?,?,?) " +
        "ON CONFLICT(day, track, pkey) DO UPDATE SET name = excluded.name, time = excluded.time, " +
        "color = excluded.color, ts = excluded.ts, ghost = excluded.ghost WHERE excluded.time < daily.time"
      ).bind(today, track, pkey, name, time, color, ts, ghost).run();
      await env.DB.prepare(
        "INSERT INTO track_plays (track, plays, finishes, last_ts) VALUES (?,0,1,?) " +
        "ON CONFLICT(track) DO UPDATE SET finishes = finishes + 1, last_ts = excluded.last_ts"
      ).bind(track, ts).run();
      const wk = weeklyOf(track);
      if (wk) {
        const sk = seasonKey(wk.season);
        const prev = await env.DB.prepare("SELECT time FROM season WHERE season = ? AND track = ? AND pkey = ?").bind(sk, track, pkey).first("time");
        await env.DB.prepare(
          "INSERT INTO season (season, track, pkey, name, time, color, date, ts) VALUES (?,?,?,?,?,?,?,?) " +
          "ON CONFLICT(season, track, pkey) DO UPDATE SET name = excluded.name, time = excluded.time, " +
          "color = excluded.color, date = excluded.date, ts = excluded.ts WHERE excluded.time < season.time"
        ).bind(sk, track, pkey, name, time, color, date, ts).run();
        if (prev == null || time < prev) wait(notifyBeaten(env, sk, track, pkey, name, time, prev, wk.index));
        await env.DB.prepare(
          "INSERT INTO season_runs (season, track, pkey, name, time, color, date, ts) VALUES (?,?,?,?,?,?,?,?)"
        ).bind(sk, track, pkey, name, time, color, date, ts).run();
        await env.DB.prepare(
          "DELETE FROM season_runs WHERE season = ? AND track = ? AND id NOT IN " +
          "(SELECT id FROM season_runs WHERE season = ? AND track = ? ORDER BY time ASC LIMIT 500)"
        ).bind(sk, track, sk, track).run();
        // Před smazáním starých sezón se uzavřou jejich výsledky (jinak by o umístění hráči přišli).
        const cur = currentSeason();
        await finalizeSeasons(env, cur);
        await env.DB.prepare("DELETE FROM season_runs WHERE season < ?").bind(seasonKey(cur - 8)).run();
        await env.DB.prepare("DELETE FROM season WHERE season < ?").bind(seasonKey(cur - 12)).run();
      }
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
  // Pravidelná úloha (cron každých 30 min): oznámení o kolech turnajů.
  async scheduled(event, env, ctx) {
    ctx.waitUntil(tournamentReminders(env).catch((e) => console.log("reminders failed", String(e))));
  },
};
