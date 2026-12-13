CREATE TABLE receipts (
  id TEXT PRIMARY KEY,
  digest TEXT NOT NULL,
  attempt TEXT NOT NULL,
  expires INTEGER NOT NULL
);
CREATE INDEX receipts_expiry ON receipts (expires);

CREATE TABLE daily_budget (
  day TEXT PRIMARY KEY,
  batches INTEGER NOT NULL
);

CREATE TABLE daily_cells (
  day TEXT NOT NULL,
  release TEXT NOT NULL,
  surface TEXT NOT NULL,
  outcome TEXT NOT NULL,
  count INTEGER NOT NULL,
  batches INTEGER NOT NULL,
  PRIMARY KEY (day, release, surface, outcome)
);
