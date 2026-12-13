-- CreateEnum
CREATE TYPE "ProtectedIntent" AS ENUM ('link_candidate', 'link_confirm', 'unlink', 'deletion_confirm');

-- CreateEnum
CREATE TYPE "LinkStatus" AS ENUM ('pending', 'confirmed', 'canceled', 'expired', 'conflict');

-- AlterTable
ALTER TABLE "AppAccount" ADD COLUMN     "deletionConfirmedAt" TIMESTAMPTZ(3);

-- AlterTable
ALTER TABLE "AppSession" ADD COLUMN     "identityId" UUID;

-- CreateTable
CREATE TABLE "ProtectedChallenge" (
    "id" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "provider" "Provider" NOT NULL,
    "intent" "ProtectedIntent" NOT NULL,
    "targetId" UUID,
    "nonce" VARCHAR(64) NOT NULL,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "consumedAt" TIMESTAMPTZ(3),

    CONSTRAINT "ProtectedChallenge_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "PendingSignInLink" (
    "id" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "provider" "Provider" NOT NULL,
    "candidateKey" CHAR(64) NOT NULL,
    "issuer" VARCHAR(255),
    "subject" VARCHAR(255),
    "status" "LinkStatus" NOT NULL DEFAULT 'pending',
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "PendingSignInLink_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "ProtectedChallenge_accountId_idx" ON "ProtectedChallenge"("accountId");

-- CreateIndex
CREATE INDEX "ProtectedChallenge_expiresAt_idx" ON "ProtectedChallenge"("expiresAt");

-- CreateIndex
CREATE INDEX "PendingSignInLink_accountId_provider_status_idx" ON "PendingSignInLink"("accountId", "provider", "status");

-- CreateIndex
CREATE INDEX "PendingSignInLink_candidateKey_status_idx" ON "PendingSignInLink"("candidateKey", "status");

-- CreateIndex
CREATE INDEX "AppSession_identityId_idx" ON "AppSession"("identityId");

-- AddForeignKey
ALTER TABLE "AppSession" ADD CONSTRAINT "AppSession_identityId_fkey" FOREIGN KEY ("identityId") REFERENCES "SignInIdentity"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ProtectedChallenge" ADD CONSTRAINT "ProtectedChallenge_accountId_fkey" FOREIGN KEY ("accountId") REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PendingSignInLink" ADD CONSTRAINT "PendingSignInLink_accountId_fkey" FOREIGN KEY ("accountId") REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE;


-- Before protected changes, the sole original binding issued all sessions for that account.
UPDATE "AppSession" AS session
SET "identityId" = identity."id"
FROM "SignInIdentity" AS identity
WHERE identity."accountId" = session."accountId"
  AND identity."original"
  AND (SELECT count(*) FROM "SignInIdentity" WHERE "accountId" = session."accountId") = 1;

UPDATE "AppSession"
SET "revokedAt" = CURRENT_TIMESTAMP
WHERE "identityId" IS NULL AND "revokedAt" IS NULL;

CREATE UNIQUE INDEX "SignInIdentity_one_original" ON "SignInIdentity" ("accountId") WHERE "original";
CREATE UNIQUE INDEX "PendingSignInLink_one_pending" ON "PendingSignInLink" ("accountId", "provider") WHERE "status" = 'pending';
