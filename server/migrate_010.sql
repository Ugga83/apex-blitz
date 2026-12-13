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
