import { weeklyOf } from "./season.js";
import { sendPush } from "./push.js";

// Pohár: 3 náhodné tratě, na každé 5 pokusů, počítá se nejlepší čas; body podle pořadí na trati,
// tabulka je vidět průběžně. Připojit se dá kdykoli do konce. Pokus se spotřebuje při startu jízdy.

export const CUP_TRACKS = 3;
export const CUP_TRIES = 5;
export const CUP_PLAYERS = 16;
export const CUP_DAYS = [1, 3, 7];
const POINTS = [10, 7, 5, 3, 2];
const RUN_GRACE_S = 600;  // jízda rozjetá těsně před koncem smí ještě dojet

const rand = (n) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

export function cupTracks() {
  const out = [];
  while (out.length < CUP_TRACKS) {
    const k = `w${1 + rand(400)}_${rand(7)}`;
    if (!out.includes(k) && weeklyOf(k)) out.push(k);
  }
  return out;
}

// players: [{id, name, color}], runs: [{track, user_id, time}]. Stejný čas = stejné body.
export function cupStandings(players, runs, tracks) {
  const rows = new Map(players.map((p) => [p.id, { id: p.id, name: p.name, color: p.color, points: 0, wins: 0, times: {}, track_points: {}, total: null }]));
  for (const k of tracks) {
    const list = runs.filter((r) => r.track === k && rows.has(r.user_id)).sort((a, b) => a.time - b.time);
    let place = 0;
    list.forEach((r, i) => {
      if (i === 0 || r.time > list[i - 1].time) place = i;
      const row = rows.get(r.user_id);
      const pts = POINTS[place] ?? 1;
      row.times[k] = r.time;
      row.track_points[k] = pts;
      row.points += pts;
      if (place === 0) row.wins++;
    });
  }
  const out = [...rows.values()];
  for (const r of out) {
    if (tracks.every((k) => r.times[k] != null)) r.total = tracks.reduce((s, k) => s + r.times[k], 0);
  }
  out.sort((x, y) => y.points - x.points || y.wins - x.wins || (x.total ?? Infinity) - (y.total ?? Infinity) || x.name.localeCompare(y.name));
  out.forEach((r, i) => { r.rank = i + 1; });
  return out;
}

export async function cupTries(env, tid, userId) {
  const out = {};
  const { results } = await env.DB.prepare("SELECT track, used FROM cup_attempts WHERE tid = ? AND user_id = ?").bind(tid, userId).all();
  for (const r of results) out[r.track] = r.used;
  return out;
}

// Zápis začátku pokusu. Vrací číslo pokusu (1–5), nebo 0, když už žádný nezbývá.
export async function cupStart(env, tid, userId, track, now) {
  const res = await env.DB.prepare(
    "INSERT INTO cup_attempts (tid, track, user_id, used, open_ts) VALUES (?,?,?,1,?) " +
    "ON CONFLICT(tid, track, user_id) DO UPDATE SET used = used + 1, open_ts = excluded.open_ts WHERE cup_attempts.used < ?"
  ).bind(tid, track, userId, now, CUP_TRIES).run();
  if (!res.meta.changes) return 0;
  return env.DB.prepare("SELECT used FROM cup_attempts WHERE tid = ? AND track = ? AND user_id = ?").bind(tid, track, userId).first("used");
}

// Výsledek rozjetého pokusu. d = načtený pohár (tournament.js `load`). Vrací {error, status} nebo {ok}.
export async function cupRun(env, d, user, b, h, now) {
  const tid = d.t.id;
  const track = String(b.track || "");
  const time = Number(b.time);
  if (!d.tracks.includes(track) || !Number.isFinite(time) || time < 1 || time > 3600) return { error: "invalid", status: 400 };
  const a = await env.DB.prepare("SELECT open_ts FROM cup_attempts WHERE tid = ? AND track = ? AND user_id = ?").bind(tid, track, user.id).first();
  if (!a || !a.open_ts) return { error: "no_attempt", status: 409 };
  if (a.open_ts >= d.t.end_ts || now > d.t.end_ts + RUN_GRACE_S) return { error: "closed", status: 409 };
  // Jízda nemůže trvat déle, než uplynulo od jejího startu (počítá se i odpočet), a musí mít platný záznam.
  if (time > now - a.open_ts + 4) return { error: "invalid", status: 400 };
  const ghost = h.cleanGhost(b.ghost);
  if (!ghost) return { error: "ghost_required", status: 422 };
  const bad = h.checkRun(track, time, ghost);
  if (bad) return { error: "rejected", status: 422, reason: bad };
  await env.DB.prepare("UPDATE cup_attempts SET open_ts = 0 WHERE tid = ? AND track = ? AND user_id = ?").bind(tid, track, user.id).run();
  const mine = d.runs.find((r) => r.track === track && r.user_id === user.id)?.time ?? null;
  if (mine != null && time >= mine) return { ok: true };
  await env.DB.prepare(
    "INSERT INTO tournament_runs (tid, track, user_id, time, ts) VALUES (?,?,?,?,?) " +
    "ON CONFLICT(tid, track, user_id) DO UPDATE SET time = excluded.time, ts = excluded.ts WHERE excluded.time < tournament_runs.time"
  ).bind(tid, track, user.id, time, now).run();
  await env.DB.prepare(
    "INSERT INTO cup_ghosts (tid, track, user_id, time, ghost) VALUES (?,?,?,?,?) " +
    "ON CONFLICT(tid, track) DO UPDATE SET user_id = excluded.user_id, time = excluded.time, ghost = excluded.ghost WHERE excluded.time < cup_ghosts.time"
  ).bind(tid, track, user.id, time, ghost).run();
  // Oznámení těm, které tahle jízda právě přeskočila (nejvýš 3, pro každého jednou za hodinu).
  if (h.wait) {
    const passed = d.runs.filter((r) => r.track === track && r.user_id !== user.id && r.time > time && (mine == null || r.time < mine))
      .sort((x, y) => x.time - y.time).slice(0, 3);
    for (const p of passed) h.wait(sendPush(env, p.user_id, "Apex Blitz", `${user.name} tě předjel v poháru ${d.t.name}.`, "cupbeat:" + tid, 3600));
  }
  return { ok: true };
}

// Duch vedoucího na trati (jen pro členy poháru).
export async function cupGhost(env, tid, track) {
  const g = await env.DB.prepare(
    "SELECT u.name AS name, g.time AS time, g.ghost AS ghost FROM cup_ghosts g JOIN users u ON u.id = g.user_id WHERE g.tid = ? AND g.track = ?"
  ).bind(tid, track).first();
  return g || {};
}

// Cron: poslední 3 hodiny poháru hráčům, kterým zbývají pokusy.
export async function cupReminders(env) {
  const now = Math.floor(Date.now() / 1000);
  const { results: ts } = await env.DB.prepare(
    "SELECT id, name FROM tournaments WHERE kind = 'cup' AND end_ts > ? AND end_ts <= ?"
  ).bind(now, now + 10800).all();
  for (const t of ts) {
    const { results: pl } = await env.DB.prepare(
      "SELECT p.user_id AS id, COALESCE((SELECT SUM(used) FROM cup_attempts a WHERE a.tid = p.tid AND a.user_id = p.user_id), 0) AS used " +
      "FROM tournament_players p WHERE p.tid = ?"
    ).bind(t.id).all();
    for (const p of pl) {
      const left = CUP_TRACKS * CUP_TRIES - p.used;
      if (left > 0) await sendPush(env, p.id, "Apex Blitz", `${t.name}: pohár končí za 3 hodiny, zbývá ti ${left} pokusů.`, "cupend:" + t.id, 8 * 86400);
    }
  }
}
