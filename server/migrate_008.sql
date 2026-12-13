-- Turnaj „každý s každým“ se zápasy do 3 výher (kind = 'duel'); starší časovky zůstávají kind = 'league'.
ALTER TABLE tournaments ADD COLUMN kind TEXT NOT NULL DEFAULT 'league';
ALTER TABLE tournaments ADD COLUMN status TEXT NOT NULL DEFAULT 'running';  -- open (lobby) | running
ALTER TABLE tournaments ADD COLUMN round_days INTEGER NOT NULL DEFAULT 2;
ALTER TABLE tournaments ADD COLUMN start_ts INTEGER NOT NULL DEFAULT 0;
-- Rozpis: kdo hraje s kým v kterém kole (a < b podle id).
CREATE TABLE IF NOT EXISTS duel_matches (
  tid TEXT NOT NULL,
  round INTEGER NOT NULL,
  a TEXT NOT NULL,
  b TEXT NOT NULL,
  PRIMARY KEY (tid, round, a)
);
-- Jízdy hráče v sérii zápasu (k = 0..4). Řádek bez času = jízda začala; bez odevzdání se počítá jako prohra.
CREATE TABLE IF NOT EXISTS duel_runs (
  tid TEXT NOT NULL,
  round INTEGER NOT NULL,
  user_id TEXT NOT NULL,
  k INTEGER NOT NULL,
  started INTEGER NOT NULL,
  time REAL,
  PRIMARY KEY (tid, round, user_id, k)
);
