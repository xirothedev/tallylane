-- CreateSchema
CREATE SCHEMA IF NOT EXISTS "public";

-- CreateEnum
CREATE TYPE "Provider" AS ENUM ('apple', 'google');

-- CreateEnum
CREATE TYPE "AuthIntent" AS ENUM ('sign_in', 'register');

-- CreateTable
CREATE TABLE "AppAccount" (
    "id" UUID NOT NULL,
    "createdAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AppAccount_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "SignInIdentity" (
    "id" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "provider" "Provider" NOT NULL,
    "issuer" VARCHAR(255) NOT NULL,
    "subject" VARCHAR(255) NOT NULL,
    "original" BOOLEAN NOT NULL,

    CONSTRAINT "SignInIdentity_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "AuthChallenge" (
    "id" UUID NOT NULL,
    "provider" "Provider" NOT NULL,
    "intent" "AuthIntent" NOT NULL,
    "nonce" VARCHAR(64) NOT NULL,
    "expiresAt" TIMESTAMPTZ(3) NOT NULL,
    "consumedAt" TIMESTAMPTZ(3),

    CONSTRAINT "AuthChallenge_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "AppSession" (
    "id" UUID NOT NULL,
    "accountId" UUID NOT NULL,
    "accessHash" CHAR(64) NOT NULL,
    "refreshHash" CHAR(64) NOT NULL,
    "accessExpiresAt" TIMESTAMPTZ(3) NOT NULL,
    "refreshExpiresAt" TIMESTAMPTZ(3) NOT NULL,
    "revokedAt" TIMESTAMPTZ(3),

    CONSTRAINT "AppSession_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "SignInIdentity_issuer_subject_key" ON "SignInIdentity"("issuer", "subject");

-- CreateIndex
CREATE UNIQUE INDEX "SignInIdentity_accountId_provider_key" ON "SignInIdentity"("accountId", "provider");

-- CreateIndex
CREATE INDEX "AuthChallenge_expiresAt_idx" ON "AuthChallenge"("expiresAt");

-- CreateIndex
CREATE UNIQUE INDEX "AppSession_accessHash_key" ON "AppSession"("accessHash");

-- CreateIndex
CREATE UNIQUE INDEX "AppSession_refreshHash_key" ON "AppSession"("refreshHash");

-- CreateIndex
CREATE INDEX "AppSession_accountId_idx" ON "AppSession"("accountId");

-- CreateIndex
CREATE INDEX "AppSession_refreshExpiresAt_idx" ON "AppSession"("refreshExpiresAt");

-- AddForeignKey
ALTER TABLE "SignInIdentity" ADD CONSTRAINT "SignInIdentity_accountId_fkey" FOREIGN KEY ("accountId") REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "AppSession" ADD CONSTRAINT "AppSession_accountId_fkey" FOREIGN KEY ("accountId") REFERENCES "AppAccount"("id") ON DELETE CASCADE ON UPDATE CASCADE;
