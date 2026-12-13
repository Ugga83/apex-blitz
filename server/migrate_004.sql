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
