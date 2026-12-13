ALTER TYPE "StaffPermission" ADD VALUE 'read_operations';
ALTER TYPE "StaffPermission" ADD VALUE 'read_support_audit';
ALTER TYPE "StaffPermission" ADD VALUE 'read_operations_audit';
ALTER TYPE "StaffPermission" ADD VALUE 'read_rollout';
ALTER TYPE "StaffPermission" ADD VALUE 'change_rollout';

CREATE TABLE "RolloutRevision" (
  "id" UUID NOT NULL,
  "capability" VARCHAR(32) NOT NULL,
  "revision" INTEGER NOT NULL,
  "staffId" UUID NOT NULL,
  "requestKey" UUID NOT NULL,
  "requestDigest" CHAR(64) NOT NULL,
  "enabled" BOOLEAN NOT NULL,
  "expiresAt" TIMESTAMPTZ(3),
  "reason" VARCHAR(32) NOT NULL,
  "changedAt" TIMESTAMPTZ(3) NOT NULL,
  CONSTRAINT "RolloutRevision_pkey" PRIMARY KEY ("capability", "revision"),
  CONSTRAINT "RolloutRevision_valid" CHECK (
    "revision" > 0 AND "enabled" = ("expiresAt" IS NOT NULL)
    AND "capability" IN ('google_sign_in', 'remote_diagnostics', 'hosted_sync')
    AND "reason" IN ('release_validation', 'incident_response', 'restore_previous')
  )
);
CREATE UNIQUE INDEX "RolloutRevision_id_key" ON "RolloutRevision"("id");
CREATE UNIQUE INDEX "RolloutRevision_staffId_requestKey_key" ON "RolloutRevision"("staffId", "requestKey");

CREATE TABLE "OperationsIncident" (
  "id" UUID NOT NULL,
  "status" VARCHAR(20) NOT NULL,
  "dependency" VARCHAR(20) NOT NULL,
  "openedAt" TIMESTAMPTZ(3) NOT NULL,
  "updatedAt" TIMESTAMPTZ(3) NOT NULL,
  CONSTRAINT "OperationsIncident_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "OperationsIncident_valid" CHECK (
    "status" IN ('investigating', 'monitoring', 'resolved')
    AND "dependency" IN ('api', 'database', 'identity', 'diagnostics', 'sync')
  )
);
