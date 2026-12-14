// Turnaj každý s každým, zápas = pevně 5 jízd. Zápas hrají dva hráči asynchronně: oba odjedou
// své jízdy v oknu kola, jízda k se porovná s jízdou k soupeře. Restart neexistuje: jízda, která se
// začala a neodevzdala, je prohraná. Nic z výsledku (ani skóre, ani výsledek jízdy) se hráči neukáže,
// dokud nemají všech 5 jízd odjetých oba. Body: za každou vyhranou jízdu 1. Při shodě bodů
// rozhoduje vzájemný zápas (u víc hráčů se stejným počtem bodů body ze zápasů jen mezi nimi).

export const MAX_RACES = 5;
export const STALE_S = 900;   // jízda bez času po 15 minutách = prohraná
const ROUND_S = (t) => t.round_days * 86400;

// Kruhový rozpis: pro n hráčů n-1 kol (u lichého počtu má jeden hráč volno).
export function schedule(ids) {
  const a = [...ids];
  if (a.length % 2) a.push(null);
  const m = a.length;
  const rounds = [];
  for (let r = 0; r < m - 1; r++) {
    const pairs = [];
    for (let i = 0; i < m / 2; i++) {
      const x = a[i], y = a[m - 1 - i];
      if (x && y) pairs.push(x < y ? [x, y] : [y, x]);
    }
    rounds.push(pairs);
    a.splice(1, 0, a.pop());
  }
  return rounds;
}

// Trať k-té jízdy v kole r (stejná pro všechny zápasy kola).
// Zápas = všech 5 jízd na jedné trati; každé kolo (soupeř) má svou trať.
export const trackFor = (tracks, round, k) => tracks[round % tracks.length];

// Stav jízdy k: none | pending | dnf | time.
function state(rows, k, now) {
  const r = rows[k];
  if (!r) return "none";
  if (r.time != null) return "time";
  return rows[k + 1] || now - r.started > STALE_S ? "dnf" : "pending";
}

// Vyhodnotí zápas z jízd obou hráčů; `closed` = kolo skončilo (chybějící jízda prohrává).
export function evalMatch(ra, rb, closed, now) {
  let wa = 0, wb = 0, processed = 0;
  const races = [];
  for (let k = 0; k < MAX_RACES; k++) {
    const sa = state(ra, k, now), sb = state(rb, k, now);
    const open = (s) => s === "none" || s === "pending";
    if ((open(sa) || open(sb)) && !closed) break;
    const ta = sa === "time" ? ra[k].time : null;
    const tb = sb === "time" ? rb[k].time : null;
    let w = "-";
    if (ta != null && tb != null) { if (ta < tb) { wa++; w = "A"; } else if (tb < ta) { wb++; w = "B"; } }
    else if (ta != null) { wa++; w = "A"; }
    else if (tb != null) { wb++; w = "B"; }
    races.push({ w, ta, tb });
    processed++;
  }
  const done = processed === MAX_RACES || closed;
  return { wa, wb, races, done, winner: !done ? null : wa > wb ? "A" : wb > wa ? "B" : "D" };
}

export function standings(players, results) {
  const rows = new Map(players.map((p) => [p.id, { ...p, points: 0, mw: 0, ml: 0, md: 0, rw: 0, rl: 0, played: 0 }]));
  for (const m of results) {
    if (!m.ev.done) continue;
    const A = rows.get(m.a), B = rows.get(m.b);
    if (!A || !B) continue;
    A.played++; B.played++;
    A.rw += m.ev.wa; A.rl += m.ev.wb; B.rw += m.ev.wb; B.rl += m.ev.wa;
    A.points += m.ev.wa; B.points += m.ev.wb;
    if (m.ev.winner === "A") { A.mw++; B.ml++; }
    else if (m.ev.winner === "B") { B.mw++; A.ml++; }
    else { A.md++; B.md++; }
  }
  // Vzájemné zápasy: body jen ze zápasů mezi hráči se stejným celkovým počtem bodů.
  for (const x of rows.values()) x.h2h = 0;
  for (const m of results) {
    if (!m.ev.done) continue;
    const A = rows.get(m.a), B = rows.get(m.b);
    if (!A || !B || A.points !== B.points) continue;
    A.h2h += m.ev.wa; B.h2h += m.ev.wb;
  }
  const out = [...rows.values()].sort((x, y) =>
    y.points - x.points || y.h2h - x.h2h || y.mw - x.mw || (y.rw - y.rl) - (x.rw - x.rl) || x.name.localeCompare(y.name));
  out.forEach((r, i) => { r.rank = i + 1; });
  return out;
}

export const currentRound = (t, now) => Math.floor((now - t.start_ts) / ROUND_S(t));
export const roundCount = (n) => (n % 2 ? n : n - 1);

// Načte rozpis a jízdy turnaje a vyhodnotí všechny zápasy.
export async function loadMatches(env, t, now) {
  const { results: ms } = await env.DB.prepare("SELECT round, a, b FROM duel_matches WHERE tid = ? ORDER BY round, a").bind(t.id).all();
  const { results: rs } = await env.DB.prepare("SELECT round, user_id, k, started, time FROM duel_runs WHERE tid = ?").bind(t.id).all();
  const by = new Map();
  for (const r of rs) {
    const key = r.round + "|" + r.user_id;
    if (!by.has(key)) by.set(key, []);
    by.get(key)[r.k] = r;
  }
  const cur = currentRound(t, now);
  return ms.map((m) => {
    const ra = by.get(m.round + "|" + m.a) || [], rb = by.get(m.round + "|" + m.b) || [];
    return { ...m, ra, rb, ev: evalMatch(ra, rb, m.round < cur, now) };
  });
}

// Zápas hráče v daném kole, jeho strana a stav jeho série.
export function myMatch(matches, round, uid) {
  const m = matches.find((x) => x.round === round && (x.a === uid || x.b === uid));
  if (!m) return null;
  const side = m.a === uid ? "A" : "B";
  return { m, side, mine: side === "A" ? m.ra : m.rb };
}

export async function startDuel(env, t, players, now) {
  const rounds = schedule(players.map((p) => p.id));
  const stmts = [];
  rounds.forEach((pairs, r) => pairs.forEach(([a, b]) =>
    stmts.push(env.DB.prepare("INSERT INTO duel_matches (tid, round, a, b) VALUES (?,?,?,?)").bind(t.id, r, a, b))));
  stmts.push(env.DB.prepare("UPDATE tournaments SET status = 'running', start_ts = ?, end_ts = ? WHERE id = ?")
    .bind(now, now + rounds.length * t.round_days * 86400, t.id));
  await env.DB.batch(stmts);
}

// Turnaj je dohraný i před koncem posledního kola, když jsou všechny zápasy odjeté oběma hráči.
export const allDone = (matches) => matches.length > 0 && matches.every((m) => m.ev.done);

// Pohled hráče: pořadí, můj aktuální zápas a rozpis mých zápasů.
export function duelView(base, t, players, matches, me, now) {
  const rounds = roundCount(Math.max(players.length, 2));
  const cur = Math.min(currentRound(t, now), rounds - 1);
  const finished = now >= t.end_ts || allDone(matches);
  const rows = standings(players, matches);
  const name = new Map(players.map((p) => [p.id, p.name]));
  const mineList = me ? matches.filter((m) => m.a === me.id || m.b === me.id).map((m) => {
    const side = m.a === me.id ? "A" : "B";
    const mine = side === "A" ? m.ra : m.rb;
    const opp = side === "A" ? m.b : m.a;
    const ev = m.ev;
    // Dokud zápas není celý odjetý (oběma), neukazuje se nic: ani skóre, ani výsledek jízd.
    const my = !ev.done ? 0 : side === "A" ? ev.wa : ev.wb, theirs = !ev.done ? 0 : side === "A" ? ev.wb : ev.wa;
    // Výsledky jízd z mé strany; časy se ukážou až po skončení zápasu.
    const races = !ev.done ? [] : ev.races.map((x) => ({
      r: x.w === "-" ? "-" : x.w === side ? "W" : "L",
      me: side === "A" ? x.ta : x.tb, opp: side === "A" ? x.tb : x.ta,
    }));
    let next_k = null;
    if (!finished && m.round === cur && !ev.done) {
      if (mine.length < MAX_RACES) next_k = mine.length;
    }
    // Průběh zápasu: kolik jízd odjel každý (jen počty, výsledky zůstávají skryté).
    const theirsRuns = side === "A" ? m.rb : m.ra;
    const ridden = (rs) => rs.filter((r) => r && r.time != null).length;
    const pending = mine.some((r, k) => r && r.time == null && state(mine, k, now) === "pending");
    return {
      round: m.round, opp, opp_name: name.get(opp) || "?", my, theirs, done: ev.done,
      result: !ev.done ? null : ev.winner === "D" ? "D" : ev.winner === side ? "W" : "L",
      races, next_k, racing: pending, current: m.round === cur,
      my_ridden: ridden(mine), opp_ridden: ridden(theirsRuns), match_track: trackFor(JSON.parse(t.tracks), m.round, 0),
      track: next_k == null ? null : trackFor(JSON.parse(t.tracks), m.round, next_k),
    };
  }) : [];
  return {
    ...base, kind: "duel", status: t.status, rounds, round: cur, round_days: t.round_days, finished,
    round_end_ts: t.start_ts + (cur + 1) * t.round_days * 86400, rows, mine: mineList,
    results: matches.filter((m) => m.ev.done).map((m) => ({ a: m.a, b: m.b, wa: m.ev.wa, wb: m.ev.wb, round: m.round })),
  };
}
