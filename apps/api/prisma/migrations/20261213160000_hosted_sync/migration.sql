CREATE TABLE "HostedSync" (
  "accountId" UUID NOT NULL PRIMARY KEY REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  "revision" INTEGER NOT NULL DEFAULT 0 CHECK ("revision" >= 0)
);
CREATE TABLE "HostedVersion" (
  "id" UUID NOT NULL PRIMARY KEY,
  "accountId" UUID NOT NULL REFERENCES "HostedSync"("accountId") ON DELETE CASCADE ON UPDATE CASCADE,
  "recordId" UUID NOT NULL,
  "kind" VARCHAR(24) NOT NULL CHECK ("kind" IN ('transactions', 'spending_accounts')),
  "requestId" UUID NOT NULL,
  "digest" CHAR(64),
  "baseRevision" INTEGER NOT NULL,
  "revision" INTEGER,
  "state" VARCHAR(12) NOT NULL CHECK ("state" IN ('pending', 'current', 'conflict', 'deleted', 'discarded')),
  "writingUntil" TIMESTAMPTZ(3),
  CHECK (("state" IN ('pending', 'discarded')) = ("revision" IS NULL))
);
CREATE UNIQUE INDEX "HostedVersion_accountId_requestId_key" ON "HostedVersion"("accountId", "requestId");
CREATE UNIQUE INDEX "HostedVersion_accountId_revision_key" ON "HostedVersion"("accountId", "revision");
CREATE INDEX "HostedVersion_accountId_kind_recordId_revision_idx" ON "HostedVersion"("accountId", "kind", "recordId", "revision");
