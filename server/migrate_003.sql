-- Denní tabulka (stupně vítězů z předchozího dne + duchové) a duch rekordu trati.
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
