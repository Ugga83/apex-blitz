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
