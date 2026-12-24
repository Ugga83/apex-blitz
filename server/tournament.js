import { weeklyOf } from "./season.js";
import { sendPush } from "./push.js";
import { cupTracks, cupStandings, cupTries, cupStart, cupRun, cupGhost, cupReminders, CUP_PLAYERS, CUP_DAYS } from "./cup.js";
import { allDone, duelView, loadMatches, myMatch, startDuel, currentRound, trackFor, roundCount, standings as duelStandings, STALE_S, MAX_RACES } from "./duel.js";

// Soukromé asynchronní turnaje: tabulka „každý s každým“ se počítá z nejlepších časů hráčů na tratích.
// Dvojice hráčů se porovná na každé trati (rychlejší čas = vítězství na trati); dvojici vyhraje, kdo vyhrál
// víc tratí (3 body), při shodě remíza (1 bod). Pro 8 hráčů je to 28 dvojic z jediné sady časů.

const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const newCode = () => Array.from(crypto.getRandomValues(new Uint8Array(6)), (b) => CODE_CHARS[b % CODE_CHARS.length]).join("");

// players: [{id, name, color}], runs: [{track, user_id, time}], closed: po skončení se chybějící čas počítá jako prohra.
export function standings(players, runs, tracks, closed) {
  const t = {};
  for (const p of players) t[p.id] = {};
  for (const r of runs) if (t[r.user_id]) t[r.user_id][r.track] = r.time;
  const rows = new Map(players.map((p) => [p.id, {
    id: p.id, name: p.name, color: p.color, points: 0, w: 0, d: 0, l: 0, track_wins: 0,
    times: t[p.id], total: tracks.every((k) => t[p.id][k] != null) ? tracks.reduce((s, k) => s + t[p.id][k], 0) : null,
  }]));
  const matrix = {};
  for (const p of players) matrix[p.id] = {};
  for (let i = 0; i < players.length; i++) {
    for (let j = i + 1; j < players.length; j++) {
      const a = players[i].id, b = players[j].id;
      let wa = 0, wb = 0;
      for (const k of tracks) {
        const ta = t[a][k], tb = t[b][k];
        if (ta != null && tb != null) { if (ta < tb) wa++; else if (tb < ta) wb++; }
        else if (closed && ta != null) wa++;
        else if (closed && tb != null) wb++;
        else if (ta != null || tb != null) { /* soupeř ještě nejel: zatím nerozhodnuto */ }
      }
      const ra = rows.get(a), rb = rows.get(b);
      ra.track_wins += wa; rb.track_wins += wb;
      if (wa + wb === 0) { matrix[a][b] = matrix[b][a] = null; continue; }
      if (wa > wb) { ra.points += 3; ra.w++; rb.l++; matrix[a][b] = "W"; matrix[b][a] = "L"; }
      else if (wb > wa) { rb.points += 3; rb.w++; ra.l++; matrix[b][a] = "W"; matrix[a][b] = "L"; }
      else { ra.points++; rb.points++; ra.d++; rb.d++; matrix[a][b] = matrix[b][a] = "D"; }
    }
  }
  const out = [...rows.values()].sort((x, y) =>
    y.points - x.points || y.w - x.w || y.track_wins - x.track_wins ||
    (x.total ?? Infinity) - (y.total ?? Infinity) || x.name.localeCompare(y.name));
  out.forEach((r, i) => { r.rank = i + 1; });
  return { rows: out, matrix };
}

const colorOf = (profile) => {
  try { const p = JSON.parse(profile || "{}").p; if (/^[0-9a-fA-F]{6}$/.test(p)) return p.toLowerCase(); } catch { /* bez profilu */ }
  return "e10600";
};

async function load(env, id) {
  const t = await env.DB.prepare("SELECT id, name, owner, tracks, max_players, created, end_ts, kind, status, round_days, start_ts FROM tournaments WHERE id = ?").bind(id).first();
  if (!t) return null;
  const { results: pl } = await env.DB.prepare(
    "SELECT u.id AS id, u.name AS name, u.profile AS profile, p.ready AS ready FROM tournament_players p JOIN users u ON u.id = p.user_id WHERE p.tid = ? ORDER BY p.joined ASC"
  ).bind(id).all();
  const { results: runs } = await env.DB.prepare("SELECT track, user_id, time FROM tournament_runs WHERE tid = ?").bind(id).all();
  const players = pl.map((p) => ({ id: p.id, name: p.name, color: colorOf(p.profile), ready: p.id === t.owner || !!p.ready }));
  const tracks = JSON.parse(t.tracks);
  const now = Math.floor(Date.now() / 1000);
  const closed = now >= t.end_ts;
  if (t.kind === "duel") {
    const matches = t.status === "running" ? await loadMatches(env, t, now) : [];
    return { t, players, runs: [], tracks, closed: closed || allDone(matches), rows: [], matrix: {}, matches, now };
  }
  if (t.kind === "cup") return { t, players, runs, tracks, closed, rows: cupStandings(players, runs, tracks), matrix: {}, now };
  return { t, players, runs, tracks, closed, ...standings(players, runs, tracks, closed) };
}

const view = (d, me) => {
  const base = {
    id: d.t.id, name: d.t.name, tracks: d.tracks, max_players: d.t.max_players, end_ts: d.t.end_ts, closed: d.closed,
    owner: d.players.find((p) => p.id === d.t.owner)?.name || "", owner_id: d.t.owner,
    joined: !!me && d.players.some((p) => p.id === me.id), me: me ? me.id : null, rows: d.rows, matrix: d.matrix,
  };
  if (d.t.kind === "cup") return { ...base, kind: "cup", finished: d.closed, players: d.players };
  if (d.t.kind !== "duel") return { ...base, kind: "league" };
  if (d.t.status !== "running") return { ...base, kind: "duel", status: "open", rounds: roundCount(Math.max(d.players.length, 2)),
    round_days: d.t.round_days, players: d.players, rows: [], mine: [], results: [] };
  return duelView({ ...base, players: d.players }, d.t, d.players, d.matches, me, d.now);
};

// `view` + u poháru moje spotřebované pokusy na tratích.
async function viewFor(env, d, user) {
  const v = view(d, user);
  if (user && d.t.kind === "cup") v.my_tries = await cupTries(env, d.t.id, user.id);
  return v;
}

// Lobby turnaje zápasů je plné (připojil se poslední hráč) → turnaj se sám zahájí a ostatním přijde oznámení.
// Volá se po připojení hráče (kód i přijatá pozvánka). `h.wait` = ctx.waitUntil pro odeslání push.
export async function autoStartIfFull(env, id, h, exceptId) {
  const d = await load(env, id);
  if (!d || d.t.kind !== "duel" || d.t.status !== "open" || d.closed) return false;
  if (d.players.length < Math.max(2, d.t.max_players)) return false;
  const now = Math.floor(Date.now() / 1000);
  // Jen jeden vítěz závodu o start (dva hráči se mohou připojit současně).
  const claim = await env.DB.prepare("UPDATE tournaments SET status = 'running' WHERE id = ? AND status = 'open'").bind(id).run();
  if (!claim.meta.changes) return false;
  await startDuel(env, d.t, d.players, now);
  await env.DB.prepare("DELETE FROM tournament_invites WHERE tid = ?").bind(id).run();
  notifyStart(env, d, h, exceptId);
  return true;
}

function notifyStart(env, d, h, exceptId) {
  if (!h.wait) return;
  for (const p of d.players) {
    if (p.id === exceptId) continue;
    h.wait(sendPush(env, p.id, "Apex Blitz", `Turnaj ${d.t.name} začal! Odjeď svůj první zápas.`, "tstart:" + d.t.id, 60));
  }
}

// Oznámení z pravidelné úlohy (cron): začátek nového kola a poslední 3 hodiny kola hráčům, kterým zbývají jízdy.
// Opakování hlídá push_log (klíč turnaj+kolo).
export async function tournamentReminders(env) {
  await cupReminders(env);
  const now = Math.floor(Date.now() / 1000);
  const { results: ts } = await env.DB.prepare(
    "SELECT id, name, tracks, round_days, start_ts, end_ts FROM tournaments WHERE kind = 'duel' AND status = 'running' AND end_ts > ?"
  ).bind(now).all();
  for (const t of ts) {
    const roundS = t.round_days * 86400;
    const rounds = Math.round((t.end_ts - t.start_ts) / roundS);
    const rd = currentRound(t, now);
    if (rd < 0 || rd >= rounds) continue;
    const { results: pl } = await env.DB.prepare(
      "SELECT u.id AS id, u.name AS name FROM tournament_players p JOIN users u ON u.id = p.user_id WHERE p.tid = ?"
    ).bind(t.id).all();
    const name = new Map(pl.map((p) => [p.id, p.name]));
    const matches = (await loadMatches(env, t, now)).filter((m) => m.round === rd);
    const sinceStart = now - (t.start_ts + rd * roundS);
    const left = t.start_ts + (rd + 1) * roundS - now;
    for (const m of matches) {
      for (const [uid, oid, mine] of [[m.a, m.b, m.ra], [m.b, m.a, m.rb]]) {
        const ridden = mine.filter((r) => r && r.time != null).length;
        if (rd > 0 && sinceStart < 7200 && ridden === 0) {
          await sendPush(env, uid, "Apex Blitz", `${t.name}: začalo kolo ${rd + 1}, hraješ proti ${name.get(oid) || "?"}.`, `rs:${t.id}:${rd}`, 8 * 86400);
        } else if (left <= 10800 && ridden < MAX_RACES) {
          await sendPush(env, uid, "Apex Blitz", `${t.name}: do konce kola zbývají 3 hodiny, máš odjeto ${ridden} / ${MAX_RACES} jízd.`, `re:${t.id}:${rd}`, 8 * 86400);
        }
      }
    }
  }
}

const REACTIONS = ["GG!", "Díky za zápas!", "Chci odvetu!"];
const rand = (n) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

// Nový pohár; vrací kód, null = zakladatel už jich má 5 běžících, "" = nepodařilo se vybrat kód.
async function createCup(env, user, name, days, now) {
  const own = await env.DB.prepare("SELECT COUNT(*) AS n FROM tournaments WHERE owner = ? AND end_ts > ?").bind(user.id, now).first("n");
  if (own >= 5) return null;
  let id = "";
  for (let i = 0; i < 8 && !id; i++) {
    const c = newCode();
    if (!(await env.DB.prepare("SELECT id FROM tournaments WHERE id = ?").bind(c).first())) id = c;
  }
  if (!id) return "";
  await env.DB.batch([
    env.DB.prepare("INSERT INTO tournaments (id, name, owner, tracks, max_players, created, end_ts, kind, status, round_days) VALUES (?,?,?,?,?,?,?,?,?,?)")
      .bind(id, name, user.id, JSON.stringify(cupTracks()), CUP_PLAYERS, now, now + days * 86400, "cup", "running", 0),
    env.DB.prepare("INSERT INTO tournament_players (tid, user_id, joined) VALUES (?,?,?)").bind(id, user.id, now),
  ]);
  return id;
}

// h = { json, user, checkRun, cleanGhost, TRACKS, wait }
export async function handleTournament(req, env, url, h) {
  const { json } = h;
  const path = url.pathname;
  const user = await h.user(req, env);
  if (path === "/api/tournament" && req.method === "GET") {
    const id = (url.searchParams.get("id") || "").toUpperCase();
    const d = await load(env, id);
    if (!d) return json({ error: "not_found" }, 404);
    const v = await viewFor(env, d, user);
    // Zakladatel v lobby vidí, komu poslal pozvánku a kdo na ni ještě neodpověděl.
    if (user && d.t.owner === user.id && d.t.kind === "duel" && d.t.status === "open") {
      const { results } = await env.DB.prepare(
        "SELECT u.id AS id, u.name AS name FROM tournament_invites i JOIN users u ON u.id = i.to_id WHERE i.tid = ? ORDER BY i.ts ASC"
      ).bind(id).all();
      v.invited = results;
    }
    return json(v);
  }
  if (!user) return json({ error: "auth" }, 401);
  if (path === "/api/tournament/mine" && req.method === "GET") {
    const { results } = await env.DB.prepare(
      "SELECT t.id AS id, t.name AS name, t.owner AS owner, t.end_ts AS end_ts, t.tracks AS tracks, t.kind AS kind, t.status AS status, " +
      "(SELECT COUNT(*) FROM tournament_players x WHERE x.tid = t.id) AS players " +
      "FROM tournaments t JOIN tournament_players p ON p.tid = t.id WHERE p.user_id = ? ORDER BY t.created DESC LIMIT 20"
    ).bind(user.id).all();
    // Skončené turnaje nesou moje konečné pořadí (`rank`, null = turnaj se nerozjel); `finished` podle konce.
    const nowS = Math.floor(Date.now() / 1000);
    const rows = [];
    for (const r of results) {
      const out = { ...r, tracks: JSON.parse(r.tracks), mine: r.owner === user.id, finished: nowS >= r.end_ts, rank: null };
      delete out.owner;
      let d = null;
      if (r.kind === "duel" && r.status === "running" && !out.finished) {
        d = await load(env, r.id);  // dohraný dřív než čas (všechny zápasy odjeté)
        out.finished = d.closed;
      }
      if (out.finished && !(r.kind === "duel" && r.status !== "running")) {
        d = d || await load(env, r.id);
        const list = r.kind === "duel" ? duelStandings(d.players, d.matches)
          : r.kind === "cup" ? d.rows.filter((x) => Object.keys(x.times).length) : d.rows;
        out.rank = list.find((x) => x.id === user.id)?.rank ?? null;
      }
      rows.push(out);
    }
    return json({ rows });
  }
  // Podklad pro úspěchy: z dohraných turnajů „zápasy po 5 jízdách“, kterých se hráč účastnil.
  if (path === "/api/tournament/achv" && req.method === "GET") {
    const nowS = Math.floor(Date.now() / 1000);
    const { results: ts } = await env.DB.prepare(
      "SELECT t.id AS id, t.name AS name, t.owner AS owner, t.tracks AS tracks, t.max_players AS max_players, t.created AS created, " +
      "t.end_ts AS end_ts, t.kind AS kind, t.status AS status, t.round_days AS round_days, t.start_ts AS start_ts " +
      "FROM tournaments t JOIN tournament_players p ON p.tid = t.id " +
      "WHERE p.user_id = ? AND t.kind = 'duel' AND t.status = 'running' AND t.end_ts <= ? ORDER BY t.end_ts DESC LIMIT 60"
    ).bind(user.id, nowS).all();
    const out = { played: 0, won: 0, unbeaten: 0, founded: 0, comeback: 0, podiums: 0, mw: 0, ml: 0, md: 0, rw: 0, rl: 0 };
    for (const t of ts) {
      const { results: pl } = await env.DB.prepare(
        "SELECT u.id AS id, u.name AS name FROM tournament_players p JOIN users u ON u.id = p.user_id WHERE p.tid = ?"
      ).bind(t.id).all();
      const matches = await loadMatches(env, t, nowS);
      const rows = duelStandings(pl, matches);
      const me = rows.find((r) => r.id === user.id);
      if (!me || me.played === 0) continue;
      out.played++;
      if (me.rank === 1) out.won++;
      if (me.rank <= 3) out.podiums++;
      out.mw += me.mw || 0; out.ml += me.ml || 0; out.md += me.md || 0;
      out.rw += me.rw || 0; out.rl += me.rl || 0;
      if (me.ml === 0 && me.mw > 0) out.unbeaten++;
      if (t.owner === user.id && pl.length >= 4) out.founded++;
      for (const m of matches) {
        if (!m.ev.done || (m.a !== user.id && m.b !== user.id)) continue;
        const side = m.a === user.id ? "A" : "B";
        if (m.ev.winner !== side) continue;
        let mine = 0, theirs = 0, down2 = false;
        for (const r of m.ev.races) {
          if (r.w === side) mine++; else if (r.w !== "-") theirs++;
          if (theirs - mine >= 2) down2 = true;
        }
        if (down2) out.comeback++;
      }
    }
    const { results: cups } = await env.DB.prepare(
      "SELECT t.id AS id FROM tournaments t JOIN tournament_players p ON p.tid = t.id " +
      "WHERE p.user_id = ? AND t.kind = 'cup' AND t.end_ts <= ? ORDER BY t.end_ts DESC LIMIT 60"
    ).bind(user.id, nowS).all();
    for (const c of cups) {
      const d = await load(env, c.id);
      const rode = d.rows.filter((r) => Object.keys(r.times).length);
      const me = rode.find((r) => r.id === user.id);
      if (!me || rode.length < 2) continue;  // pohár bez soupeře se nepočítá
      out.played++;
      if (me.rank <= 3) out.podiums++;
      if (d.t.owner === user.id && rode.length >= 4) out.founded++;
      if (me.rank !== 1) continue;
      out.won++;
      if (me.wins === d.tracks.length) out.unbeaten++;
      if (me.wins === 0) out.comeback++;
    }
    return json(out);
  }
  // Duch vedoucího na trati poháru.
  if (path === "/api/tournament/ghost" && req.method === "GET") {
    const id = (url.searchParams.get("id") || "").toUpperCase();
    const mine = await env.DB.prepare("SELECT 1 AS x FROM tournament_players WHERE tid = ? AND user_id = ?").bind(id, user.id).first();
    if (!mine) return json({ error: "not_member" }, 403);
    return json(await cupGhost(env, id, url.searchParams.get("track") || ""));
  }
  if (req.method !== "POST") return json({ error: "method" }, 405);
  let b;
  try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
  const now = Math.floor(Date.now() / 1000);

  if (path === "/api/tournament/create") {
    const tracks = [...new Set(Array.isArray(b.tracks) ? b.tracks.map(String) : [])].filter((k) => h.TRACKS.has(k) || (weeklyOf(k)?.season <= 400)).slice(0, 16);
    const maxp = Math.max(2, Math.min(16, parseInt(b.max_players, 10) || 8));
    const duel = b.kind === "duel";
    const days = Math.max(1, Math.min(30, parseInt(b.days, 10) || 7));
    const roundDays = Math.max(1, Math.min(7, parseInt(b.round_days, 10) || 2));
    const name = String(b.name || "").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, 24) || "Turnaj";
    if (b.kind === "cup") {
      const cupDays = CUP_DAYS.includes(parseInt(b.days, 10)) ? parseInt(b.days, 10) : 3;
      const nid = await createCup(env, user, name === "Turnaj" ? "Pohár" : name, cupDays, now);
      if (!nid) return json({ error: nid === null ? "too_many" : "code" }, nid === null ? 429 : 500);
      const v = view(await load(env, nid), user);
      v.my_tries = {};
      return json(v);
    }
    if (!tracks.length) return json({ error: "tracks" }, 400);
    const own = await env.DB.prepare("SELECT COUNT(*) AS n FROM tournaments WHERE owner = ? AND end_ts > ?").bind(user.id, now).first("n");
    if (own >= 5) return json({ error: "too_many" }, 429);
    let id = "";
    for (let i = 0; i < 8; i++) {
      id = newCode();
      if (!(await env.DB.prepare("SELECT id FROM tournaments WHERE id = ?").bind(id).first())) break;
      id = "";
    }
    if (!id) return json({ error: "code" }, 500);
    // Turnaj zápasů je do startu v lobby (end_ts = platnost lobby 14 dní); časovka běží hned.
    await env.DB.prepare(
      "INSERT INTO tournaments (id, name, owner, tracks, max_players, created, end_ts, kind, status, round_days) VALUES (?,?,?,?,?,?,?,?,?,?)"
    ).bind(id, name, user.id, JSON.stringify(tracks), maxp, now, now + (duel ? 14 : days) * 86400,
      duel ? "duel" : "league", duel ? "open" : "running", roundDays).run();
    await env.DB.prepare("INSERT INTO tournament_players (tid, user_id, joined) VALUES (?,?,?)").bind(id, user.id, now).run();
    return json(view(await load(env, id), user));
  }

  const id = String(b.id || "").toUpperCase();
  const d = await load(env, id);
  if (!d) return json({ error: "not_found" }, 404);

  if (path === "/api/tournament/join") {
    if (d.players.some((p) => p.id === user.id)) return json(await viewFor(env, d, user));
    if (d.closed || (d.t.kind === "duel" && d.t.status !== "open")) return json({ error: "closed" }, 409);
    if (d.players.length >= d.t.max_players) return json({ error: "full" }, 409);
    await env.DB.prepare("INSERT OR IGNORE INTO tournament_players (tid, user_id, joined) VALUES (?,?,?)").bind(id, user.id, now).run();
    await autoStartIfFull(env, id, h, user.id);
    return json(await viewFor(env, await load(env, id), user));
  }

  if (path === "/api/tournament/cup/start" || path === "/api/tournament/cup/run") {
    if (d.t.kind !== "cup") return json({ error: "invalid" }, 400);
    if (!d.players.some((p) => p.id === user.id)) return json({ error: "not_member" }, 403);
    if (path.endsWith("/start")) {
      const track = String(b.track || "");
      if (d.closed) return json({ error: "closed" }, 409);
      if (!d.tracks.includes(track)) return json({ error: "invalid" }, 400);
      const used = await cupStart(env, id, user.id, track, now);
      return used ? json({ used, track }) : json({ error: "no_tries" }, 409);
    }
    const r = await cupRun(env, d, user, b, h, now);
    if (r.error) return json({ error: r.error, reason: r.reason }, r.status);
    return json(await viewFor(env, await load(env, id), user));
  }

  // Připravenost v lobby (informace pro zakladatele, kdo je připraven).
  if (path === "/api/tournament/ready") {
    if (d.t.kind !== "duel" || d.t.status !== "open") return json({ error: "closed" }, 409);
    if (!d.players.some((p) => p.id === user.id)) return json({ error: "not_member" }, 403);
    await env.DB.prepare("UPDATE tournament_players SET ready = ? WHERE tid = ? AND user_id = ?").bind(b.ready ? 1 : 0, id, user.id).run();
    return json(view(await load(env, id), user));
  }

  // Zakladatel odebere pozvánku (hráč, který ji dosud nepřijal) z lobby.
  if (path === "/api/tournament/uninvite") {
    if (d.t.owner !== user.id) return json({ error: "not_owner" }, 403);
    if (d.t.kind !== "duel" || d.t.status !== "open") return json({ error: "closed" }, 409);
    await env.DB.prepare("DELETE FROM tournament_invites WHERE tid = ? AND to_id = ?").bind(id, String(b.user_id || "")).run();
    return json({ ok: true });
  }

  // Rychlá reakce soupeři (push): jen mezi členy téhož turnaje, četnost hlídá push_log.
  if (path === "/api/tournament/react") {
    const text = REACTIONS[parseInt(b.code, 10)];
    if (!text) return json({ error: "invalid" }, 400);
    const ids = new Set(d.players.map((p) => p.id));
    const to = String(b.to || "");
    if (!ids.has(user.id) || !ids.has(to) || to === user.id) return json({ error: "not_member" }, 403);
    if (h.wait) h.wait(sendPush(env, to, "Apex Blitz", `${user.name}: ${text}`, "react:" + id + ":" + user.id, 20));
    return json({ ok: true });
  }

  // Odveta: nový turnaj téhož formátu s novými náhodnými tratěmi, ostatním hráčům přijde pozvánka.
  if (path === "/api/tournament/rematch") {
    if (d.t.kind === "cup") {
      if (!d.closed) return json({ error: "closed" }, 409);
      if (!d.players.some((p) => p.id === user.id)) return json({ error: "not_member" }, 403);
      const days = CUP_DAYS.find((x) => x * 86400 >= d.t.end_ts - d.t.created) || 7;
      const name = (d.t.name.replace(/ – odveta$/, "") + " – odveta").slice(0, 24);
      const nid = await createCup(env, user, name, days, now);
      if (!nid) return json({ error: nid === null ? "too_many" : "code" }, nid === null ? 429 : 500);
      for (const p of d.players) {
        if (p.id === user.id) continue;
        await env.DB.prepare("INSERT OR IGNORE INTO tournament_invites (tid, to_id, from_id, ts) VALUES (?,?,?,?)").bind(nid, p.id, user.id, now).run();
        if (h.wait) h.wait(sendPush(env, p.id, "Apex Blitz", `${user.name} zve na odvetu: ${name}.`, "invite:" + nid, 3600));
      }
      const v = view(await load(env, nid), user);
      v.my_tries = {};
      return json(v);
    }
    if (d.t.kind !== "duel" || !d.closed || d.t.status !== "running") return json({ error: "closed" }, 409);
    if (!d.players.some((p) => p.id === user.id)) return json({ error: "not_member" }, 403);
    const own = await env.DB.prepare("SELECT COUNT(*) AS n FROM tournaments WHERE owner = ? AND end_ts > ?").bind(user.id, now).first("n");
    if (own >= 5) return json({ error: "too_many" }, 429);
    const tracks = [];
    while (tracks.length < d.tracks.length) {
      const k = `w${1 + rand(400)}_${rand(7)}`;
      if (!tracks.includes(k) && weeklyOf(k)) tracks.push(k);
    }
    let nid = "";
    for (let i = 0; i < 8 && !nid; i++) {
      const c = newCode();
      if (!(await env.DB.prepare("SELECT id FROM tournaments WHERE id = ?").bind(c).first())) nid = c;
    }
    if (!nid) return json({ error: "code" }, 500);
    const name = (d.t.name.replace(/ – odveta$/, "") + " – odveta").slice(0, 24);
    await env.DB.batch([
      env.DB.prepare("INSERT INTO tournaments (id, name, owner, tracks, max_players, created, end_ts, kind, status, round_days) VALUES (?,?,?,?,?,?,?,?,?,?)")
        .bind(nid, name, user.id, JSON.stringify(tracks), d.t.max_players, now, now + 14 * 86400, "duel", "open", d.t.round_days),
      env.DB.prepare("INSERT INTO tournament_players (tid, user_id, joined) VALUES (?,?,?)").bind(nid, user.id, now),
      ...d.players.filter((p) => p.id !== user.id).map((p) =>
        env.DB.prepare("INSERT OR IGNORE INTO tournament_invites (tid, to_id, from_id, ts) VALUES (?,?,?,?)").bind(nid, p.id, user.id, now)),
    ]);
    for (const p of d.players) {
      if (p.id !== user.id && h.wait) h.wait(sendPush(env, p.id, "Apex Blitz", `${user.name} zve na odvetu: turnaj ${name}.`, "invite:" + nid, 3600));
    }
    return json(view(await load(env, nid), user));
  }

  // Zrušení turnaje: jen zakladatel, jen dokud neskončil. Smaže se úplně; ostatní hráči dostanou oznámení.
  if (path === "/api/tournament/cancel") {
    if (d.t.owner !== user.id) return json({ error: "not_owner" }, 403);
    if (d.closed) return json({ error: "closed" }, 409);
    for (const p of d.players) {
      if (p.id !== user.id && h.wait) h.wait(sendPush(env, p.id, "Apex Blitz", `Turnaj ${d.t.name} byl zrušen.`, "tcancel:" + id, 60));
    }
    await env.DB.batch([
      env.DB.prepare("DELETE FROM duel_runs WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM duel_matches WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM tournament_runs WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM cup_attempts WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM cup_ghosts WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM tournament_invites WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM tournament_players WHERE tid = ?").bind(id),
      env.DB.prepare("DELETE FROM tournaments WHERE id = ?").bind(id),
    ]);
    return json({ ok: true });
  }

  if (path === "/api/tournament/start") {
    if (d.t.kind !== "duel" || d.t.status !== "open") return json({ error: "closed" }, 409);
    if (d.t.owner !== user.id) return json({ error: "not_owner" }, 403);
    if (d.players.length < 2) return json({ error: "few_players" }, 409);
    await startDuel(env, d.t, d.players, now);
    await env.DB.prepare("DELETE FROM tournament_invites WHERE tid = ?").bind(id).run();
    notifyStart(env, d, h, user.id);
    return json(view(await load(env, id), user));
  }

  if (path === "/api/tournament/duel/start") {
    if (d.t.kind !== "duel" || d.t.status !== "running" || d.closed) return json({ error: "closed" }, 409);
    const round = currentRound(d.t, now);
    const mm = myMatch(d.matches, round, user.id);
    if (!mm) return json({ error: "bye" }, 409);
    if (mm.m.ev.done || mm.mine.length >= MAX_RACES) return json({ error: "match_done" }, 409);
    const k = mm.mine.length;
    const res = await env.DB.prepare("INSERT OR IGNORE INTO duel_runs (tid, round, user_id, k, started) VALUES (?,?,?,?,?)")
      .bind(id, round, user.id, k, now).run();
    if (!res.meta.changes) return json({ error: "already_started" }, 409);
    return json({ k, round, track: trackFor(d.tracks, round, k) });
  }

  if (path === "/api/tournament/duel/run") {
    if (d.t.kind !== "duel" || d.t.status !== "running" || d.closed) return json({ error: "closed" }, 409);
    const round = currentRound(d.t, now);
    const k = parseInt(b.k, 10);
    const time = Number(b.time);
    const row = await env.DB.prepare("SELECT started, time FROM duel_runs WHERE tid = ? AND round = ? AND user_id = ? AND k = ?")
      .bind(id, round, user.id, k).first();
    if (!row || row.time != null) return json({ error: "invalid" }, 400);
    if (now - row.started > STALE_S) return json({ error: "late" }, 409);
    const track = trackFor(d.tracks, round, k);
    // Jízda nemůže trvat déle, než uplynulo od jejího startu (počítá se i odpočet), a musí projít kontrolou.
    if (!Number.isFinite(time) || time < 1 || time > now - row.started + 4) return json({ error: "invalid" }, 400);
    const bad = h.checkRun(track, time, h.cleanGhost(b.ghost));
    if (bad) return json({ error: "rejected", reason: bad }, 422);
    await env.DB.prepare("UPDATE duel_runs SET time = ? WHERE tid = ? AND round = ? AND user_id = ? AND k = ? AND time IS NULL")
      .bind(time, id, round, user.id, k).run();
    // Odjel jsem všech 5 jízd a soupeř ještě ne → oznámení, že je na řadě.
    const mm = myMatch(d.matches, round, user.id);
    if (mm && h.wait) {
      const timed = (rs) => rs.filter((r) => r && r.time != null).length;
      const oppRuns = mm.side === "A" ? mm.m.rb : mm.m.ra;
      if (timed(mm.mine) + 1 >= MAX_RACES && timed(oppRuns) < MAX_RACES) {
        const opp = mm.side === "A" ? mm.m.b : mm.m.a;
        h.wait(sendPush(env, opp, "Apex Blitz", `${user.name} odjel všech ${MAX_RACES} jízd zápasu. Teď jsi na řadě ty.`, `oppdone:${id}:${round}`, 3600));
      }
    }
    return json(view(await load(env, id), user));
  }

  if (path === "/api/tournament/run") {
    if (d.t.kind !== "league") return json({ error: "invalid" }, 400);  // pohár jede přes cup/start a cup/run
    const track = String(b.track || "");
    const time = Number(b.time);
    if (!d.players.some((p) => p.id === user.id)) return json({ error: "not_member" }, 403);
    if (d.closed) return json({ error: "closed" }, 409);
    if (!d.tracks.includes(track) || !Number.isFinite(time) || time < 1 || time > 3600) return json({ error: "invalid" }, 400);
    const bad = h.checkRun(track, time, h.cleanGhost(b.ghost));
    if (bad) return json({ error: "rejected", reason: bad }, 422);
    await env.DB.prepare(
      "INSERT INTO tournament_runs (tid, track, user_id, time, ts) VALUES (?,?,?,?,?) " +
      "ON CONFLICT(tid, track, user_id) DO UPDATE SET time = excluded.time, ts = excluded.ts WHERE excluded.time < tournament_runs.time"
    ).bind(id, track, user.id, time, now).run();
    return json(view(await load(env, id), user));
  }
  return json({ error: "method" }, 405);
}
