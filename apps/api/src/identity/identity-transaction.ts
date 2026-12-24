import { and } from "@prisma/orm-postgres/orm-client";
import type { OrmClient, TransactionClient } from "../prisma/types.js";
import type { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { isTransactionConflict } from "../prisma/errors.js";
import { credentialHash } from "./credentials.js";

export function candidateKey(identity: { issuer: string; subject: string }) {
  return credentialHash(JSON.stringify([identity.issuer, identity.subject]));
}

export async function retrySerializableTransaction<T>(
  database: Database,
  operation: (tx: TransactionClient) => Promise<T>,
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await database.client.transaction(operation, { isolationLevel: "Serializable" });
    } catch (error) {
      if (!isTransactionConflict(error)) throw error;
      await new Promise((resolve) => setTimeout(resolve, 2 ** attempt));
    }
  }
  throw new ApiError("UNAVAILABLE");
}

export function invalidateCandidate(orm: OrmClient, key: string, now: Date, except?: string) {
  return orm.public.PendingSignInLink.where((l) =>
    and(
      l.candidateKey.eq(key),
      l.status.eq("pending"),
      l.expiresAt.gt(now),
      ...(except ? [l.id.neq(except)] : []),
    ),
  ).updateAndCount({ status: "conflict", issuer: null, subject: null });
}

export async function identityIsBlocked(orm: OrmClient, key: string, challengeCreatedAt: Date) {
  const guard = await orm.public.IdentityDeletionGuard.select("releasedAt")
    .where({ candidateKey: key })
    .first();
  return guard !== null && (guard.releasedAt === null || challengeCreatedAt <= guard.releasedAt);
}
