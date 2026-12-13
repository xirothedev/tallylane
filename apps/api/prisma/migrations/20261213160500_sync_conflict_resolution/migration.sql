ALTER TABLE "HostedVersion" ADD COLUMN "resolvesId" UUID;
CREATE UNIQUE INDEX "HostedVersion_accountId_resolvesId_key" ON "HostedVersion"("accountId", "resolvesId");
