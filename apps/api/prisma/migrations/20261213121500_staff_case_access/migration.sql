CREATE TYPE "StaffPermission" AS ENUM ('read_support_case');
CREATE TYPE "StaffAuditPurpose" AS ENUM ('handle_deletion_support');
CREATE TYPE "StaffReadOutcome" AS ENUM ('disclosed');

CREATE TABLE "StaffIdentity" (
    "id" UUID NOT NULL,
    "handle" VARCHAR(128) NOT NULL,
    "disabledAt" TIMESTAMPTZ(3),

    CONSTRAINT "StaffIdentity_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "StaffPermissionGrant" (
    "staffId" UUID NOT NULL,
    "permission" "StaffPermission" NOT NULL,

    CONSTRAINT "StaffPermissionGrant_pkey" PRIMARY KEY ("staffId","permission")
);

CREATE TABLE "StaffChallenge" (
    "id" UUID NOT NULL,
    "nonce" VARCHAR(64) NOT NULL,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "consumedAt" TIMESTAMPTZ(3),

    CONSTRAINT "StaffChallenge_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "StaffSession" (
    "id" UUID NOT NULL,
    "staffId" UUID NOT NULL,
    "accessHash" CHAR(64) NOT NULL,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "revokedAt" TIMESTAMPTZ(3),

    CONSTRAINT "StaffSession_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "StaffReadAudit" (
    "id" UUID NOT NULL,
    "staffId" UUID NOT NULL,
    "caseId" UUID NOT NULL,
    "action" "StaffPermission" NOT NULL,
    "purpose" "StaffAuditPurpose" NOT NULL,
    "outcome" "StaffReadOutcome" NOT NULL,
    "occurredAt" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "StaffReadAudit_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "StaffIdentity_handle_key" ON "StaffIdentity"("handle");
CREATE INDEX "StaffChallenge_expiresAt_idx" ON "StaffChallenge"("expiresAt");
CREATE UNIQUE INDEX "StaffSession_accessHash_key" ON "StaffSession"("accessHash");
CREATE INDEX "StaffSession_staffId_idx" ON "StaffSession"("staffId");
CREATE INDEX "StaffSession_expiresAt_idx" ON "StaffSession"("expiresAt");
CREATE INDEX "StaffReadAudit_occurredAt_idx" ON "StaffReadAudit"("occurredAt");

ALTER TABLE "StaffPermissionGrant" ADD CONSTRAINT "StaffPermissionGrant_staffId_fkey" FOREIGN KEY ("staffId") REFERENCES "StaffIdentity"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "StaffSession" ADD CONSTRAINT "StaffSession_staffId_fkey" FOREIGN KEY ("staffId") REFERENCES "StaffIdentity"("id") ON DELETE CASCADE ON UPDATE CASCADE;
