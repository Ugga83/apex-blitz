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
  created_ts INTEGER NOT NULL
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
