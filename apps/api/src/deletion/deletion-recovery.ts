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
  const requests = await database.orm.public.DeletionRequest.where((r) => r.confirmedAt.isNotNull())
    .orderBy([(r) => r.confirmedAt.asc(), (r) => r.id.asc()])
    .select("id", "accountId", "confirmedAt", "receiptHash", "expiresAt")
    .include("identityDeletionGuards", (g) => g.select("candidateKey"))
    .all();
  return JSON.stringify({
    version: 1,
    deletions: requests.map(
      ({ id, accountId, confirmedAt, receiptHash, expiresAt, identityDeletionGuards }) => ({
        accountId,
        requestId: id,
        confirmedAt: confirmedAt?.toISOString(),
        receiptHash: expiresAt > new Date() ? receiptHash : null,
        candidateKeys: identityDeletionGuards.map(({ candidateKey }) => candidateKey).sort(),
      }),
    ),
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
    if (await tx.orm.public.DeletionRecovery.where({ digest }).first()) return;
    const now = new Date();
    for (const { accountId, requestId, confirmedAt, receiptHash, candidateKeys } of deletions) {
      const account = await tx.orm.public.AppAccount.select("id").where({ id: accountId }).first();
      const previous = await tx.orm.public.DeletionRequest.where({ accountId }).first();
      if (previous && previous.id !== requestId) {
        if (previous.confirmedAt) throw new Error("Conflicting confirmed deletion");
        await tx.orm.public.DeletionRequest.where({ id: previous.id }).deleteAll();
      }
      const confirmed = new Date(confirmedAt);
      const expiresAt = new Date(confirmed.getTime() + receiptDuration);
      await tx.orm.public.DeletionRequest.upsert({
        create: { id: requestId, accountId, confirmedAt: confirmed, expiresAt, receiptHash },
        update: { confirmedAt: confirmed, expiresAt, receiptHash },
      });
      if (account) await fenceAccount(tx, requestId, accountId, now);
      else if (!previous?.completedAt) await queueCleanup(tx, requestId, now);
      for (const key of candidateKeys) {
        await fenceIdentity(tx, requestId, key, now);
      }
      if (previous?.completedAt) {
        await tx.orm.public.IdentityDeletionGuard.where({ requestId }).updateAndCount({
          releasedAt: now,
        });
      }
    }
    await tx.orm.public.DeletionRecovery.upsert({
      create: { digest },
      update: {},
    });
  });
}
