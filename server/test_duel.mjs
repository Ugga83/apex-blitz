// Testy čisté logiky turnajů: node server/test_duel.mjs (bez databáze a sítě).
import assert from "node:assert/strict";
import { schedule, evalMatch, standings, roundCount, trackFor, MAX_RACES, STALE_S } from "./duel.js";
import { standings as leagueStandings } from "./tournament.js";

let n = 0;
const t = (name, fn) => { fn(); n++; console.log("ok  " + name); };
const run = (times) => times.map((x) => ({ time: x, started: 0 }));

t("rozpis: každý s každým právě jednou", () => {
  for (const cnt of [2, 3, 4, 5, 6, 8]) {
    const ids = Array.from({ length: cnt }, (_, i) => "p" + i);
    const seen = new Set();
    const rounds = schedule(ids);
    assert.equal(rounds.length, roundCount(cnt));
    for (const pairs of rounds) {
      const inRound = new Set();
      for (const [a, b] of pairs) {
        assert.ok(!inRound.has(a) && !inRound.has(b), "hráč dvakrát v kole");
        inRound.add(a); inRound.add(b);
        const key = [a, b].sort().join("|");
        assert.ok(!seen.has(key), "dvojice dvakrát " + key);
        seen.add(key);
      }
    }
    assert.equal(seen.size, cnt * (cnt - 1) / 2);
  }
});

t("trať zápasu je pro všechny jízdy kola stejná", () => {
  const tr = ["a", "b", "c"];
  for (let k = 0; k < MAX_RACES; k++) assert.equal(trackFor(tr, 1, k), "b");
  assert.equal(trackFor(tr, 3, 0), "a");
});

t("zápas se nevyhodnotí, dokud nejedou oba všech 5", () => {
  const a = run([10, 10, 10, 10, 10]);
  const b = run([11, 11, 11]);
  const ev = evalMatch(a, b, false, 100);
  assert.equal(ev.done, false);
  assert.equal(ev.winner, null);
});

t("rychlejší čas vyhrává jízdu, vítěz zápasu podle počtu jízd", () => {
  const ev = evalMatch(run([10, 10, 10, 20, 20]), run([11, 11, 11, 15, 15]), false, 100);
  assert.equal(ev.done, true);
  assert.equal(ev.wa, 3); assert.equal(ev.wb, 2);
  assert.equal(ev.winner, "A");
  assert.deepEqual(ev.races.map((r) => r.w), ["A", "A", "A", "B", "B"]);
});

t("shodný počet jízd = remíza", () => {
  const ev = evalMatch(run([1, 1, 5, 5, 3]), run([2, 2, 4, 4, 3]), true, 100);
  assert.equal(ev.winner, "D");
});

t("po konci kola chybějící jízdy prohrávají", () => {
  const ev = evalMatch(run([10, 10]), [], true, 100);
  assert.equal(ev.done, true);
  assert.equal(ev.winner, "A");
  assert.equal(ev.wa, 2);
});

t("rozjetá jízda bez času po 15 minutách je prohraná", () => {
  const a = [{ time: null, started: 0 }];
  const b = run([20, 20, 20, 20, 20]);
  const stale = evalMatch(a, b, false, STALE_S + 5);
  assert.equal(stale.wb >= 1, true);
  const fresh = evalMatch(a, b, false, 60);
  assert.equal(fresh.done, false);
});

t("tabulka: body = vyhrané jízdy, tiebreak vzájemný zápas", () => {
  const players = [{ id: "a", name: "A" }, { id: "b", name: "B" }, { id: "c", name: "C" }];
  const ev = (wa, wb) => ({ done: true, wa, wb, winner: wa > wb ? "A" : wb > wa ? "B" : "D" });
  const rows = standings(players, [
    { a: "a", b: "b", ev: ev(3, 2) },
    { a: "b", b: "c", ev: ev(3, 2) },
    { a: "a", b: "c", ev: ev(2, 3) },
  ]);
  // všichni 5 bodů; vzájemné zápasy: a 3+2, b 2+3, c 3+2 → shoda → výhry zápasů / rozdíl jízd
  assert.equal(rows.length, 3);
  assert.deepEqual(rows.map((r) => r.rank), [1, 2, 3]);
  assert.equal(rows.reduce((s, r) => s + r.points, 0), 15);
});

t("časovka: rychlejší na víc tratích vyhrává dvojici", () => {
  const players = [{ id: "a", name: "A", color: "x" }, { id: "b", name: "B", color: "x" }];
  const runs = [
    { track: "t1", user_id: "a", time: 10 }, { track: "t1", user_id: "b", time: 12 },
    { track: "t2", user_id: "a", time: 20 }, { track: "t2", user_id: "b", time: 19 },
    { track: "t3", user_id: "a", time: 30 }, { track: "t3", user_id: "b", time: 33 },
  ];
  const { rows, matrix } = leagueStandings(players, runs, ["t1", "t2", "t3"], false);
  assert.equal(rows[0].id, "a");
  assert.equal(matrix.a.b, "W");
  assert.equal(rows[0].points, 3);
});

console.log(`\n${n} testů prošlo`);
