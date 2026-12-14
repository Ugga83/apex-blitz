-- Připravenost hráčů v lobby turnaje.
ALTER TABLE tournament_players ADD COLUMN ready INTEGER NOT NULL DEFAULT 0;
