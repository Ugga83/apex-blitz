-- Všechny jízdy měsíce (sezónní tabulka ukazuje každý čas, ne jen nejlepší od hráče).
-- Tabulka `season` (nejlepší čas hráče) zůstává pro odznaky a upozornění na předjetí.
CREATE TABLE IF NOT EXISTS season_runs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  season TEXT NOT NULL,         -- YYYY-MM
  track TEXT NOT NULL,
  pkey TEXT NOT NULL,
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  date TEXT NOT NULL,
  ts INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_season_runs ON season_runs (season, track, time);
-- Doplnění už známých jízd: časy z `times` zapsané v tomto měsíci a nejlepší časy z `season`.
INSERT INTO season_runs (season, track, pkey, name, time, color, date, ts)
SELECT strftime('%Y-%m', ts, 'unixepoch', '+1 hour'), track, COALESCE('u:' || user_id, 'n:' || lower(name)), name, time, color, date, ts
FROM times WHERE strftime('%Y-%m', ts, 'unixepoch', '+1 hour') = strftime('%Y-%m', 'now', '+1 hour');
INSERT INTO season_runs (season, track, pkey, name, time, color, date, ts)
SELECT s.season, s.track, s.pkey, s.name, s.time, s.color, s.date, s.ts FROM season s
WHERE NOT EXISTS (SELECT 1 FROM season_runs r WHERE r.season = s.season AND r.track = s.track AND r.pkey = s.pkey AND r.time = s.time);
