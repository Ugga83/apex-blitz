-- XP hráče (synchronizuje se s účtem) a žebříček denní výzvy.
ALTER TABLE users ADD COLUMN xp INTEGER NOT NULL DEFAULT 0;
CREATE TABLE IF NOT EXISTS challenge (
  day TEXT NOT NULL,            -- závodní den podle času v Praze, YYYY-MM-DD (z něj plyne trať i modifikátor)
  pkey TEXT NOT NULL,           -- "u:<id účtu>" nebo "n:<jméno>" pro hráče bez účtu
  name TEXT NOT NULL,
  time REAL NOT NULL,
  color TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (day, pkey)
);
CREATE INDEX IF NOT EXISTS idx_challenge_time ON challenge (day, time);
