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
