// Týdenní sezóny: stejná čísla a vzorce jako v klientu (scripts/track/season.gd).
// Sezóna začíná každé pondělí o půlnoci (Praha), má 7 tratí "w<sezóna>_<index>" (index 0–6).
export const EPOCH_DAY = 20801; // pondělí 14. 12. 2026 (dny od 1. 1. 1970)
export const SEASON_DAYS = 7;
export const SEASON_TRACKS = 7;
// Nejkratší možná týdenní trať v px (generátor dává 24 221–32 001 px); server délku nezná, kontroluje se tímto spodním odhadem.
export const WEEKLY_MIN_LEN = 24000;
// Odznak chce aspoň tolik odjetých tratí ze 7 (jinak by stačilo dojet jednu a být druhý ze dvou).
export const MIN_TRACKS_FOR_TIER = 4;

export const seasonOfDay = (dayNum) => Math.max(Math.floor((dayNum - EPOCH_DAY) / SEASON_DAYS) + 1, 1);
export const seasonKey = (n) => "W" + String(n).padStart(4, "0");
export const seasonNumOfKey = (key) => parseInt(String(key).slice(1), 10) || 0;
export const weeklyOf = (id) => {
  const m = /^w(\d{1,5})_([0-6])$/.exec(String(id));
  return m && m[1] === String(parseInt(m[1], 10)) ? { season: parseInt(m[1], 10), index: parseInt(m[2], 10) } : null;
};

// Pořadí sezóny: na každé trati dostane hráč 100 · (počet − pořadí + 1) / počet bodů (první 100, poslední 100/počet),
// nejeté tratě 0; skóre = průměr bodů ze všech 7 tratí. Vstup: řádky {track, pkey, name, time} (nejlepší čas hráče na trati).
export function computeBoard(rows) {
  const byTrack = new Map();
  for (const r of rows) {
    if (!byTrack.has(r.track)) byTrack.set(r.track, []);
    byTrack.get(r.track).push(r);
  }
  const players = new Map();
  for (const list of byTrack.values()) {
    const total = list.length;
    list.sort((a, b) => a.time - b.time);
    list.forEach((r, i) => {
      // shodný čas = shodné pořadí
      const place = i > 0 && list[i - 1].time === r.time ? list[i - 1]._place : i + 1;
      r._place = place;
      let p = players.get(r.pkey);
      if (!p) players.set(r.pkey, (p = { pkey: r.pkey, name: r.name, sum: 0, tracks: 0 }));
      p.sum += (100 * (total - place + 1)) / total;
      p.tracks += 1;
      p.name = r.name;
    });
  }
  const out = [...players.values()].map((p) => ({ pkey: p.pkey, name: p.name, tracks: p.tracks, score: p.sum / SEASON_TRACKS }));
  out.sort((a, b) => b.score - a.score || b.tracks - a.tracks || (a.name < b.name ? -1 : 1));
  out.forEach((r, i) => { r.place = i > 0 && out[i - 1].score === r.score && out[i - 1].tracks === r.tracks ? out[i - 1].place : i + 1; });
  return out;
}

// Odznak za umístění v sezóně: TOP 3 zlato, TOP 10 stříbro, TOP 25 (nebo 10 %) bronz; chce aspoň MIN_TRACKS_FOR_TIER tratí.
export const tierOf = (place, total, tracks) =>
  tracks < MIN_TRACKS_FOR_TIER ? 0 : place <= 3 ? 1 : place <= 10 ? 2 : place <= Math.max(25, Math.ceil(total * 0.1)) ? 3 : 0;

// ---- Medaile za týdenní trať ----
// Průběžné medaile (během týdne): zlato = nejlepších 10 % hráčů na trati, stříbro 25 %, bronz 50 %; chce aspoň MIN_PLAYERS_FOR_MEDAL hráčů.
// Konečné medaile po skončení týdne: TOP 3 na trati (zlato, stříbro, bronz), také jen při aspoň MIN_PLAYERS_FOR_MEDAL hráčích.
export const MIN_PLAYERS_FOR_MEDAL = 4;

// Hranice průběžných medailí z vzestupně seřazených časů trati: [bronz, stříbro, zlato] (čas hráče na hraničním místě), jinak nuly.
export function medalCuts(times) {
  const n = times.length;
  if (n < MIN_PLAYERS_FOR_MEDAL) return { cut: [0, 0, 0], ranks: [0, 0, 0] };
  const g = Math.max(1, Math.ceil(n * 0.1));
  const s = Math.max(g + 1, Math.ceil(n * 0.25));
  const b = Math.min(n, Math.max(s + 1, Math.ceil(n * 0.5)));
  return { cut: [times[b - 1], times[s - 1], times[g - 1]], ranks: [b, s, g] };
}

// Průběžná medaile hráče s časem `time` (0 = žádná, 1 bronz … 3 zlato).
export function liveMedal(time, cuts) {
  for (let m = 3; m >= 1; m--) if (cuts.cut[m - 1] > 0 && time <= cuts.cut[m - 1]) return m;
  return 0;
}

// Konečné medaile TOP 3 na každé trati sezóny. Vstup: řádky {track, pkey, name, time}; výstup: [{track, pkey, name, place, total, time}].
export function computeTrackMedals(rows) {
  const byTrack = new Map();
  for (const r of rows) {
    if (!byTrack.has(r.track)) byTrack.set(r.track, []);
    byTrack.get(r.track).push(r);
  }
  const out = [];
  for (const [track, list] of byTrack) {
    if (list.length < MIN_PLAYERS_FOR_MEDAL) continue;
    list.sort((a, b) => a.time - b.time);
    list.forEach((r, i) => {
      const place = i > 0 && list[i - 1].time === r.time ? list[i - 1]._place : i + 1;
      r._place = place;
      if (place <= 3) out.push({ track, pkey: r.pkey, name: r.name, place, total: list.length, time: r.time });
    });
  }
  return out;
}
