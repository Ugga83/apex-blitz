-- Veřejné ID účtu, omezení změny přezdívky, statistiky pro profil přítele, přátelé a pozvánky do turnaje.
ALTER TABLE users ADD COLUMN public_id TEXT;
ALTER TABLE users ADD COLUMN name_changed_ts INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN stats TEXT;
UPDATE users SET public_id = substr(hex(randomblob(2)),1,4) || '-' || substr(hex(randomblob(2)),1,4) WHERE public_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_public ON users (public_id);

-- Jeden řádek na dvojici: žádost od user_id pro friend_id; accepted = přátelé v obou směrech.
CREATE TABLE IF NOT EXISTS friendships (
  user_id TEXT NOT NULL,
  friend_id TEXT NOT NULL,
  status TEXT NOT NULL,         -- pending | accepted
  ts INTEGER NOT NULL,
  PRIMARY KEY (user_id, friend_id)
);
CREATE INDEX IF NOT EXISTS idx_friends_friend ON friendships (friend_id);
CREATE TABLE IF NOT EXISTS tournament_invites (
  tid TEXT NOT NULL,
  to_id TEXT NOT NULL,
  from_id TEXT NOT NULL,
  ts INTEGER NOT NULL,
  PRIMARY KEY (tid, to_id)
);
CREATE INDEX IF NOT EXISTS idx_invites_to ON tournament_invites (to_id);
