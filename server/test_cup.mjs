// Testy Poháru: node server/test_cup.mjs  (databáze v paměti přes node:sqlite, bez sítě).
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { cupStandings, cupTracks, CUP_TRIES } from "./cup.js";
import { handleTournament } from "./tournament.js";

const db = new DatabaseSync(":memory:");
// schema.sql + migrace po jednotlivých příkazech (co už existuje, se přeskočí).
const dir = new URL("./", import.meta.url);
for (const f of ["schema.sql", ...readdirSync(dir).filter((x) => /^migrate_\d+\.sql$/.test(x)).sort()]) {
  for (const q of readFileSync(new URL(f, dir), "utf8").replace(/--.*$/gm, "").split(";")) {
    if (!q.trim()) continue;
    try { db.exec(q); } catch (e) { if (!/duplicate column|already exists|no such column|UNIQUE/i.test(e.message)) throw new Error(f + ": " + e.message); }
  }
}
const stmt = (sql, args = []) => ({
  bind: (...a) => stmt(sql, a),
  first: async (col) => { const r = db.prepare(sql).get(...args) ?? null; return r && col ? r[col] : r; },
  all: async () => ({ results: db.prepare(sql).all(...args) }),
  run: async () => ({ meta: { changes: Number(db.prepare(sql).run(...args).changes) } }),
});
const env = { DB: { prepare: (sql) => stmt(sql), batch: async (list) => { for (const s of list) await s.run(); } } };

const users = {};
for (const [id, name] of [["a", "Adam"], ["b", "Bara"], ["c", "Cyril"]]) {
  db.prepare("INSERT INTO users (id, name, email, created_ts) VALUES (?,?,?,0)").run(id, name, id + "@test");
  users[id] = { id, name };
}
let clock = 1_800_000_000;
Date.now = () => clock * 1000;
const h = {
  json: (body, status = 200) => ({ body, status }),
  user: async (req) => users[req.who] ?? null,
  checkRun: (track, time) => (time < 5 ? "too_fast" : null),
  cleanGhost: (g) => g || null,
  TRACKS: new Set(),
};
const call = async (who, path, body, query = "") =>
  handleTournament({ who, method: body ? "POST" : "GET", json: async () => body }, env, new URL("http://x" + path + query), h);
let n = 0;
const t = async (name, fn) => { await fn(); n++; console.log("ok  " + name); };

await t("body podle pořadí, stejný čas = stejné body, bez času 0", () => {
  const p = ["a", "b", "c"].map((id) => ({ id, name: id }));
  const rows = cupStandings(p, [{ track: "t1", user_id: "a", time: 10 }, { track: "t1", user_id: "b", time: 10 }, { track: "t2", user_id: "b", time: 9 }], ["t1", "t2"]);
  assert.deepEqual(rows.map((r) => [r.id, r.points, r.wins]), [["b", 20, 2], ["a", 10, 1], ["c", 0, 0]]);
  assert.equal(rows[0].total, 19);
});

await t("tratě poháru jsou tři různé týdenní", () => {
  const k = cupTracks();
  assert.equal(new Set(k).size, 3);
  assert.ok(k.every((x) => /^w\d+_[0-6]$/.test(x)));
});

let cup;
await t("založení, připojení kdykoli, start a zápis času", async () => {
  cup = (await call("a", "/api/tournament/create", { kind: "cup", days: 1, name: "" })).body;
  assert.equal(cup.kind, "cup");
  assert.equal(cup.tracks.length, 3);
  assert.equal(cup.end_ts, clock + 86400);
  await call("b", "/api/tournament/join", { id: cup.id });
  const tr = cup.tracks[0];
  assert.equal((await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 30, ghost: "g" })).body.error, "no_attempt");
  assert.equal((await call("a", "/api/tournament/cup/start", { id: cup.id, track: tr })).body.used, 1);
  assert.equal((await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 30, ghost: "g" })).body.error, "invalid", "čas delší než od startu");
  clock += 40;
  assert.equal((await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 30 })).body.error, "ghost_required");
  const v = (await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 30, ghost: "ghostA" })).body;
  assert.equal(v.rows[0].id, "a");
  assert.equal(v.rows[0].points, 10);
  assert.equal(v.my_tries[tr], 1);
  assert.equal((await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 20, ghost: "g" })).body.error, "no_attempt", "jeden pokus = jeden čas");
});

await t("duch patří vedoucímu a horší čas ho nepřepíše", async () => {
  const tr = cup.tracks[0];
  await call("b", "/api/tournament/cup/start", { id: cup.id, track: tr });
  clock += 40;
  await call("b", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 29, ghost: "ghostB" });
  assert.equal((await call("a", "/api/tournament/ghost", null, `?id=${cup.id}&track=${tr}`)).body.ghost, "ghostB");
  await call("a", "/api/tournament/cup/start", { id: cup.id, track: tr });
  clock += 40;
  const v = (await call("a", "/api/tournament/cup/run", { id: cup.id, track: tr, time: 33, ghost: "slow" })).body;
  assert.equal(v.rows.find((r) => r.id === "a").times[tr], 30);
  assert.equal((await call("b", "/api/tournament/ghost", null, `?id=${cup.id}&track=${tr}`)).body.name, "Bara");
  assert.equal((await call("c", "/api/tournament/ghost", null, `?id=${cup.id}&track=${tr}`)).status, 403);
});

await t(`nejvýš ${CUP_TRIES} pokusů na trať`, async () => {
  const tr = cup.tracks[1];
  for (let i = 1; i <= CUP_TRIES; i++) assert.equal((await call("a", "/api/tournament/cup/start", { id: cup.id, track: tr })).body.used, i);
  assert.equal((await call("a", "/api/tournament/cup/start", { id: cup.id, track: tr })).body.error, "no_tries");
});

await t("stará cesta /run pohár nepřijme", async () => {
  assert.equal((await call("a", "/api/tournament/run", { id: cup.id, track: cup.tracks[0], time: 10 })).status, 400);
});

await t("po konci: nejde startovat, pořadí v seznamu, úspěchy, odveta", async () => {
  clock += 90000;
  assert.equal((await call("a", "/api/tournament/cup/start", { id: cup.id, track: cup.tracks[2] })).body.error, "closed");
  const mine = (await call("b", "/api/tournament/mine", null)).body.rows.find((r) => r.id === cup.id);
  assert.equal(mine.finished, true);
  assert.equal(mine.rank, 1);
  const achv = (await call("b", "/api/tournament/achv", null)).body;
  assert.equal(achv.played, 1);
  assert.equal(achv.won, 1);
  const again = (await call("b", "/api/tournament/rematch", { id: cup.id })).body;
  assert.equal(again.kind, "cup");
  assert.equal(again.end_ts, clock + 86400);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM tournament_invites WHERE tid = ?").get(again.id).n, 1);
});

await t("zrušení smaže i pokusy a duchy", async () => {
  const c = (await call("c", "/api/tournament/create", { kind: "cup", days: 3 })).body;
  await call("c", "/api/tournament/cup/start", { id: c.id, track: c.tracks[0] });
  await call("c", "/api/tournament/cancel", { id: c.id });
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM cup_attempts WHERE tid = ?").get(c.id).n, 0);
});
console.log(`\n${n} testů prošlo`);
