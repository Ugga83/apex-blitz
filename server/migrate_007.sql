-- Soukromé asynchronní turnaje (pozvánkový kód): každý hráč odjede svůj čas na každé trati v okně,
-- tabulka „každý s každým“ se počítá z těchto časů (viz tournament.js).
CREATE TABLE IF NOT EXISTS tournaments (
  id TEXT PRIMARY KEY,          -- pozvánkový kód, 6 znaků
  name TEXT NOT NULL,
  owner TEXT NOT NULL,          -- users.id zakladatele
  tracks TEXT NOT NULL,         -- JSON pole id tratí
  max_players INTEGER NOT NULL,
  created INTEGER NOT NULL,
  end_ts INTEGER NOT NULL       -- do kdy se jezdí (unix s)
);
CREATE TABLE IF NOT EXISTS tournament_players (
  tid TEXT NOT NULL,
  user_id TEXT NOT NULL,
  joined INTEGER NOT NULL,
  PRIMARY KEY (tid, user_id)
);
CREATE TABLE IF NOT EXISTS tournament_runs (
  tid TEXT NOT NULL,
  track TEXT NOT NULL,
  user_id TEXT NOT NULL,
  time REAL NOT NULL,           -- nejlepší čas hráče na trati v turnaji
  ts INTEGER NOT NULL,
  PRIMARY KEY (tid, track, user_id)
);
CREATE INDEX IF NOT EXISTS idx_tplayers_user ON tournament_players (user_id);
