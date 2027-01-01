import { and } from "@prisma/orm-postgres/orm-client";
import type { PostgresClient } from "@prisma/orm-postgres/runtime";
import type { Contract } from "../prisma/contract.d.js";
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import type { Database } from "../database.js";
import { sqlState } from "../database-errors.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash } from "./credentials.js";

export function candidateKey(identity: { issuer: string; subject: string }) {
  return credentialHash(JSON.stringify([identity.issuer, identity.subject]));
}

/** Serialization failure and deadlock: PostgreSQL asks the client to run the transaction again. */
const serializationStates: readonly string[] = ["40001", "40P01"];

/**
 * Runs a Serializable transaction again after a conflict.
 *
 * `alsoRetry` adds SQLSTATEs that are safe to retry for this operation, such as a unique
 * violation the next attempt resolves by reading the winning row.
 */
export async function retrySerializableTransaction<T>(
  database: Database,
  operation: (tx: PostgresTransactionContext<Contract>) => Promise<T>,
  alsoRetry: readonly string[] = [],
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await database.client.transaction(operation, { isolationLevel: "Serializable" });
    } catch (error) {
      const state = sqlState(error);
      if (!state || ![...serializationStates, ...alsoRetry].includes(state)) throw error;
      // Jitter keeps transactions that conflicted once from retrying in step.
      const delay = 2 ** attempt * (1 + Math.random());
      await new Promise((resolve) => setTimeout(resolve, delay));
    }
  }
  throw new ApiError("UNAVAILABLE");
}

export function invalidateCandidate(
  orm: PostgresClient<Contract>["orm"],
  key: string,
  now: Date,
  except?: string,
) {
  return orm.public.PendingSignInLink.where((l) =>
    and(
      l.candidateKey.eq(key),
      l.status.eq("pending"),
      l.expiresAt.gt(now),
      ...(except ? [l.id.neq(except)] : []),
    ),
  ).updateAndCount({ status: "conflict", issuer: null, subject: null });
}

export async function identityIsBlocked(
  orm: PostgresClient<Contract>["orm"],
  key: string,
  challengeCreatedAt: Date,
) {
  const guard = await orm.public.IdentityDeletionGuard.select("releasedAt")
    .where({ candidateKey: key })
    .first();
  return guard !== null && (guard.releasedAt === null || challengeCreatedAt <= guard.releasedAt);
}
