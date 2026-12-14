-- Push notifikace (Firebase Cloud Messaging): tokeny zařízení a omezení četnosti.
CREATE TABLE IF NOT EXISTS push_tokens (
  token TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  ts INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_push_user ON push_tokens (user_id);
CREATE TABLE IF NOT EXISTS push_log (
  user_id TEXT NOT NULL,
  k TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (user_id, k)
);
