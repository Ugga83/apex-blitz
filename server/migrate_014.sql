-- Stav „online“ přátel: poslední aktivita, kde hráč je (menu / závod) a zda ji smí ukazovat.
ALTER TABLE users ADD COLUMN last_seen INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN activity TEXT NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN show_online INTEGER NOT NULL DEFAULT 1;
