CREATE TABLE IF NOT EXISTS times (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  track TEXT NOT NULL,
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  date TEXT NOT NULL,
  ts INTEGER NOT NULL,
  user_id TEXT
);
CREATE INDEX IF NOT EXISTS idx_times_track_time ON times (track, time);
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,          -- Google "sub"
  email TEXT NOT NULL,
  name TEXT NOT NULL,
  created_ts INTEGER NOT NULL,
  profile TEXT                  -- JSON {p,s,h}: barvy formule
);
CREATE TABLE IF NOT EXISTS sessions (
  token TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  created_ts INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS login_codes (
  state TEXT PRIMARY KEY,
  token TEXT,
  created_ts INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS daily (
  day TEXT NOT NULL,            -- závodní den podle času v Praze, YYYY-MM-DD
  track TEXT NOT NULL,
  pkey TEXT NOT NULL,           -- "u:<id účtu>" nebo "n:<jméno>" pro hráče bez účtu
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  ts INTEGER NOT NULL,
  ghost TEXT,                   -- "<krok>:<base64 float32 [x,y,natočení,ujetá vzdálenost]*N>"
  PRIMARY KEY (day, track, pkey)
);
CREATE INDEX IF NOT EXISTS idx_daily_time ON daily (day, track, time);
CREATE TABLE IF NOT EXISTS record_ghost (
  track TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  ghost TEXT NOT NULL
);
-- Sezónní tabulka: nejlepší čas hráče na trati v kalendářním měsíci (podle času v Praze).
CREATE TABLE IF NOT EXISTS season (
  season TEXT NOT NULL,         -- YYYY-MM
  track TEXT NOT NULL,
  pkey TEXT NOT NULL,           -- "u:<id účtu>" nebo "n:<jméno>" pro hráče bez účtu
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  date TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (season, track, pkey)
);
CREATE INDEX IF NOT EXISTS idx_season_time ON season (season, track, time);
-- XP účtu (migrate_005.sql) a žebříček denní výzvy.
-- ALTER TABLE users ADD COLUMN xp INTEGER NOT NULL DEFAULT 0;
CREATE TABLE IF NOT EXISTS challenge (
  day TEXT NOT NULL,
  pkey TEXT NOT NULL,
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (day, pkey)
);
CREATE INDEX IF NOT EXISTS idx_challenge_time ON challenge (day, time);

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

-- Konečné medaile TOP 3 na týdenních tratích (zapisuje je Worker líně po skončení sezóny, viz finalizeSeasons).
-- Nasazení: npx wrangler d1 execute apex-blitz --remote --file=migrate_010.sql, pak wrangler deploy.
CREATE TABLE IF NOT EXISTS track_medals (
  season TEXT NOT NULL,         -- W0012
  track INTEGER NOT NULL,       -- pořadí tratě v sezóně 0–6
  pkey TEXT NOT NULL,
  name TEXT NOT NULL,
  place INTEGER NOT NULL,       -- 1 zlato, 2 stříbro, 3 bronz
  total INTEGER NOT NULL,       -- kolik hráčů trať jelo
  time REAL NOT NULL,
  PRIMARY KEY (season, track, pkey)
);
CREATE INDEX IF NOT EXISTS idx_track_medals_pkey ON track_medals (pkey, season);

-- migrate_011.sql: veřejné ID, přátelé, pozvánky
-- ALTER TABLE users ADD COLUMN public_id TEXT; ALTER TABLE users ADD COLUMN name_changed_ts INTEGER NOT NULL DEFAULT 0; ALTER TABLE users ADD COLUMN stats TEXT;
CREATE TABLE IF NOT EXISTS friendships (
  user_id TEXT NOT NULL,
  friend_id TEXT NOT NULL,
  status TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (user_id, friend_id)
);
CREATE TABLE IF NOT EXISTS tournament_invites (
  tid TEXT NOT NULL,
  to_id TEXT NOT NULL,
  from_id TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (tid, to_id)
);

-- Pohár (kind = 'cup'): počet pokusů na trati a duch vedoucího.
CREATE TABLE IF NOT EXISTS cup_attempts (
  tid TEXT NOT NULL,
  track TEXT NOT NULL,
  user_id TEXT NOT NULL,
  used INTEGER NOT NULL,      -- rozjeté pokusy (nejvýš 5)
  open_ts INTEGER NOT NULL,   -- začátek rozjetého pokusu (0 = žádný)
  PRIMARY KEY (tid, track, user_id)
);
CREATE TABLE IF NOT EXISTS cup_ghosts (
  tid TEXT NOT NULL,
  track TEXT NOT NULL,
  user_id TEXT NOT NULL,
  time REAL NOT NULL,
  ghost TEXT NOT NULL,
  PRIMARY KEY (tid, track)
);
