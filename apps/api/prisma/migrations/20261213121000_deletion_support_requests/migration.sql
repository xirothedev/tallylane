CREATE TYPE "SupportRequestStatus" AS ENUM ('open', 'canceled', 'expired');

ALTER TYPE "ProtectedIntent" ADD VALUE 'support_deletion_open';

CREATE TABLE "DeletionSupportRequest" (
    "id" UUID NOT NULL,
    "reference" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "bindingId" UUID NOT NULL,
    "provider" "Provider" NOT NULL,
    "status" "SupportRequestStatus" NOT NULL DEFAULT 'open',
    "openedAt" TIMESTAMPTZ(3) NOT NULL,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "closedAt" TIMESTAMPTZ(3),

    CONSTRAINT "DeletionSupportRequest_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "DeletionSupportRequest_closure" CHECK (("status" = 'open') = ("closedAt" IS NULL))
);

CREATE UNIQUE INDEX "DeletionSupportRequest_reference_key" ON "DeletionSupportRequest"("reference");
CREATE UNIQUE INDEX "DeletionSupportRequest_one_open" ON "DeletionSupportRequest"("accountId") WHERE "status" = 'open';
CREATE INDEX "DeletionSupportRequest_accountId_status_idx" ON "DeletionSupportRequest"("accountId", "status");
CREATE INDEX "DeletionSupportRequest_status_expiresAt_idx" ON "DeletionSupportRequest"("status", "expiresAt");
CREATE INDEX "DeletionSupportRequest_closedAt_idx" ON "DeletionSupportRequest"("closedAt");

ALTER TABLE "DeletionSupportRequest" ADD CONSTRAINT "DeletionSupportRequest_accountId_fkey" FOREIGN KEY ("accountId") REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE;
