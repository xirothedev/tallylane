-- CreateEnum
CREATE TYPE "DeletionStepKind" AS ENUM ('provider_access', 'hosted_storage', 'account_data');

-- CreateEnum
CREATE TYPE "DeletionStepState" AS ENUM ('queued', 'running', 'completed', 'failed');

-- AlterTable
ALTER TABLE "AuthChallenge" ADD COLUMN     "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- AlterTable
ALTER TABLE "ProtectedChallenge" ADD COLUMN     "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

-- CreateTable
CREATE TABLE "DeletionRequest" (
    "id" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "receiptHash" CHAR(64),
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "confirmedAt" TIMESTAMPTZ(3),
    "completedAt" TIMESTAMPTZ(3),

    CONSTRAINT "DeletionRequest_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "DeletionStep" (
    "id" UUID NOT NULL,
    "requestId" UUID NOT NULL,
    "kind" "DeletionStepKind" NOT NULL,
    "state" "DeletionStepState" NOT NULL DEFAULT 'queued',
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "nextAttemptAt" TIMESTAMPTZ(3) NOT NULL,
    "leaseToken" UUID,
    "leaseUntil" TIMESTAMPTZ(3),

    CONSTRAINT "DeletionStep_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "IdentityDeletionGuard" (
    "candidateKey" CHAR(64) NOT NULL,
    "requestId" UUID NOT NULL,
    "releasedAt" TIMESTAMPTZ(3),

    CONSTRAINT "IdentityDeletionGuard_pkey" PRIMARY KEY ("candidateKey")
);

-- CreateTable
CREATE TABLE "DeletionRecovery" (
    "digest" CHAR(64) NOT NULL,

    CONSTRAINT "DeletionRecovery_pkey" PRIMARY KEY ("digest")
);

-- CreateIndex
CREATE UNIQUE INDEX "DeletionRequest_accountId_key" ON "DeletionRequest"("accountId");

-- CreateIndex
CREATE UNIQUE INDEX "DeletionRequest_receiptHash_key" ON "DeletionRequest"("receiptHash");

-- CreateIndex
CREATE INDEX "DeletionRequest_expiresAt_idx" ON "DeletionRequest"("expiresAt");

-- CreateIndex
CREATE INDEX "DeletionStep_state_nextAttemptAt_idx" ON "DeletionStep"("state", "nextAttemptAt");

-- CreateIndex
CREATE UNIQUE INDEX "DeletionStep_requestId_kind_key" ON "DeletionStep"("requestId", "kind");

-- CreateIndex
CREATE INDEX "IdentityDeletionGuard_requestId_idx" ON "IdentityDeletionGuard"("requestId");

-- AddForeignKey
ALTER TABLE "DeletionStep" ADD CONSTRAINT "DeletionStep_requestId_fkey" FOREIGN KEY ("requestId") REFERENCES "DeletionRequest"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "IdentityDeletionGuard" ADD CONSTRAINT "IdentityDeletionGuard_requestId_fkey" FOREIGN KEY ("requestId") REFERENCES "DeletionRequest"("id") ON DELETE CASCADE ON UPDATE CASCADE;
