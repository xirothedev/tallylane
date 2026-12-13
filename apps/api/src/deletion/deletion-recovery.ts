import { z } from "zod";
import type { Database } from "../database.js";
import { credentialHash } from "../identity/credentials.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import { fenceAccount, fenceIdentity, queueCleanup, receiptDuration } from "./account-deletions.js";

const entrySchema = z.strictObject({
  accountId: z.uuid(),
  requestId: z.uuid(),
  confirmedAt: z.iso.datetime(),
  receiptHash: z
    .string()
    .regex(/^[a-f0-9]{64}$/)
    .nullable(),
  candidateKeys: z.array(z.string().regex(/^[a-f0-9]{64}$/)),
});
const evidenceSchema = z.strictObject({
  version: z.literal(1),
  deletions: z.array(entrySchema),
});

export async function exportDeletionEvidence(database: Database) {
  const requests = await database.deletionRequest.findMany({
    where: { confirmedAt: { not: null } },
    orderBy: [{ confirmedAt: "asc" }, { id: "asc" }],
    select: {
      id: true,
      accountId: true,
      confirmedAt: true,
      receiptHash: true,
      expiresAt: true,
      guards: { select: { candidateKey: true } },
    },
  });
  return JSON.stringify({
    version: 1,
    deletions: requests.map(({ id, accountId, confirmedAt, receiptHash, expiresAt, guards }) => ({
      accountId,
      requestId: id,
      confirmedAt: confirmedAt?.toISOString(),
      receiptHash: expiresAt > new Date() ? receiptHash : null,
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
  await retrySerializableTransaction(database, async (tx) => {
    if (await tx.deletionRecovery.findUnique({ where: { digest } })) return;
    const now = new Date();
    for (const { accountId, requestId, confirmedAt, receiptHash, candidateKeys } of deletions) {
      const account = await tx.appAccount.findUnique({
        where: { id: accountId },
        select: { id: true },
      });
      const previous = await tx.deletionRequest.findUnique({ where: { accountId } });
      if (previous && previous.id !== requestId) {
        if (previous.confirmedAt) throw new Error("Conflicting confirmed deletion");
        await tx.deletionRequest.delete({ where: { id: previous.id } });
      }
      const confirmed = new Date(confirmedAt);
      const expiresAt = new Date(confirmed.getTime() + receiptDuration);
      await tx.deletionRequest.upsert({
        where: { id: requestId },
        update: { confirmedAt: confirmed, expiresAt, receiptHash },
        create: { id: requestId, accountId, confirmedAt: confirmed, expiresAt, receiptHash },
      });
      if (account) await fenceAccount(tx, requestId, accountId, now);
      else if (!previous?.completedAt) await queueCleanup(tx, requestId, now);
      for (const key of candidateKeys) {
        await fenceIdentity(tx, requestId, key, now);
      }
      if (previous?.completedAt) {
        await tx.identityDeletionGuard.updateMany({
          where: { requestId },
          data: { releasedAt: now },
        });
      }
    }
    await tx.deletionRecovery.upsert({ where: { digest }, create: { digest }, update: {} });
  });
}
