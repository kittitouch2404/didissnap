-- Didis license server (Cloudflare D1) — run any number of times (IF NOT EXISTS)
CREATE TABLE IF NOT EXISTS accounts (
  id TEXT PRIMARY KEY,            -- login ID (lowercase)
  salt TEXT NOT NULL,
  hash TEXT NOT NULL,             -- PBKDF2-SHA256(password)
  hw TEXT NOT NULL DEFAULT '',    -- bound machine id (12 hex, same as DL-XXXX-XXXX-XXXX)
  hw2 TEXT NOT NULL DEFAULT '',   -- second machine fingerprint (hash of BIOS UUID), '' = unknown
  feat INTEGER NOT NULL DEFAULT 1,
  exp_days INTEGER NOT NULL DEFAULT 0,  -- days since 2020-01-01 UTC, 0 = forever
  disabled INTEGER NOT NULL DEFAULT 0,
  note TEXT NOT NULL DEFAULT '',
  token_hash TEXT NOT NULL DEFAULT '',  -- sha256 of the device refresh token
  fails INTEGER NOT NULL DEFAULT 0,
  lock_until INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL DEFAULT 0,
  last_seen INTEGER NOT NULL DEFAULT 0,
  last_ver TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS events (
  ts INTEGER NOT NULL,
  id TEXT NOT NULL,
  act TEXT NOT NULL,
  hw TEXT NOT NULL DEFAULT '',
  ip TEXT NOT NULL DEFAULT '',
  info TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS events_id ON events(id, ts);
