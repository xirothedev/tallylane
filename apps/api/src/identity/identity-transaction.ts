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

function retryablePostgresCode(error: unknown): "40001" | "40P01" | undefined {
  let current: unknown = error;
  for (let depth = 0; depth < 5 && current && typeof current === "object"; depth++) {
    const candidate = current as { sqlState?: unknown; code?: unknown; cause?: unknown };
    if (candidate.sqlState === "40001" || candidate.sqlState === "40P01") return candidate.sqlState;
    if (candidate.code === "40001" || candidate.code === "40P01") return candidate.code;
    current = candidate.cause;
  }
  return undefined;
}

export async function retrySerializableTransaction<T>(
  database: Database,
  operation: (tx: PostgresTransactionContext<Contract>) => Promise<T>,
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await database.client.transaction(operation, { isolationLevel: "Serializable" });
    } catch (error) {
      const state = sqlState(error);
      const known = state === "40001" || state === "40P01";
      if (!known && !retryablePostgresCode(error)) throw error;
      await new Promise((resolve) => setTimeout(resolve, 2 ** attempt));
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
