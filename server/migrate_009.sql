-- Týdenní sezóny: konečné výsledky uplynulých sezón (zapisuje je Worker líně po skončení sezóny)
-- a počítadlo her na tratích (podklad pro budoucí turnaje o nejhranější tratě).
-- Pozn.: sloupec `season` v tabulkách `season` a `season_runs` je nově "W0012" (číslo týdne) místo "YYYY-MM".
CREATE TABLE IF NOT EXISTS season_results (
  season TEXT NOT NULL,         -- W0012
  pkey TEXT NOT NULL,
  name TEXT NOT NULL,
  score REAL NOT NULL,          -- průměr bodů ze 7 tratí (0–100)
  place INTEGER NOT NULL,
  total INTEGER NOT NULL,       -- kolik hráčů sezónu jelo
  tracks INTEGER NOT NULL,      -- kolik ze 7 tratí hráč odjel
  PRIMARY KEY (season, pkey)
);
CREATE INDEX IF NOT EXISTS idx_season_results_pkey ON season_results (pkey, season);
CREATE TABLE IF NOT EXISTS track_plays (
  track TEXT PRIMARY KEY,
  plays INTEGER NOT NULL DEFAULT 0,     -- kolikrát se trať rozjela (POST /api/play)
  finishes INTEGER NOT NULL DEFAULT 0,  -- kolik dojetých jízd server přijal (POST /api/times)
  last_ts INTEGER NOT NULL DEFAULT 0
);
