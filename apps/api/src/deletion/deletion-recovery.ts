import { z } from "zod";
import type { Database } from "../database.js";
import { credentialHash } from "../identity/credentials.js";
import { identityTransaction, invalidateCandidate } from "../identity/identity-transaction.js";
import { fenceAccount, receiptDuration } from "./account-deletions.js";

const entrySchema = z.strictObject({
  accountId: z.uuid(),
  requestId: z.uuid(),
  confirmedAt: z.iso.datetime(),
  candidateKeys: z.array(z.string().regex(/^[a-f0-9]{64}$/)),
});
const evidenceSchema = z.strictObject({
  version: z.literal(1),
  deletions: z.array(entrySchema),
});

export async function exportDeletionEvidence(database: Database) {
  const requests = await database.deletionRequest.findMany({
    where: { confirmedAt: { not: null } },
    orderBy: { id: "asc" },
    select: {
      id: true,
      accountId: true,
      confirmedAt: true,
      guards: { select: { candidateKey: true } },
    },
  });
  return JSON.stringify({
    version: 1,
    deletions: requests.map(({ id, accountId, confirmedAt, guards }) => ({
      accountId,
      requestId: id,
      confirmedAt: confirmedAt?.toISOString(),
      candidateKeys: guards.map(({ candidateKey }) => candidateKey).sort(),
    })),
  });
}

export async function reconcileDeletionEvidence(
  database: Database,
  evidence: string,
  digest: string,
) {
  if ((await credentialHash(evidence)) !== digest)
    throw new Error("Deletion evidence digest mismatch");
  const { deletions } = evidenceSchema.parse(JSON.parse(evidence));
  await identityTransaction(database, async (tx) => {
    for (const { accountId, requestId, confirmedAt, candidateKeys } of deletions) {
      const account = await tx.appAccount.findUnique({
        where: { id: accountId },
        select: { id: true },
      });
      if (!account) continue;
      const previous = await tx.deletionRequest.findUnique({ where: { accountId } });
      if (previous && previous.id !== requestId) {
        if (previous.confirmedAt) throw new Error("Conflicting confirmed deletion");
        await tx.deletionRequest.delete({ where: { id: previous.id } });
      }
      const confirmed = new Date(confirmedAt);
      const expiresAt = new Date(confirmed.getTime() + receiptDuration);
      await tx.deletionRequest.upsert({
        where: { id: requestId },
        update: { confirmedAt: confirmed, expiresAt },
        create: { id: requestId, accountId, confirmedAt: confirmed, expiresAt },
      });
      await fenceAccount(tx, requestId, accountId, confirmed);
      for (const candidateKey of candidateKeys) {
        await tx.identityDeletionGuard.upsert({
          where: { candidateKey },
          create: { candidateKey, requestId },
          update: { requestId, releasedAt: null },
        });
        await invalidateCandidate(tx, candidateKey);
      }
    }
    await tx.deletionRecovery.upsert({ where: { digest }, create: { digest }, update: {} });
  });
}
