import { Prisma } from "../generated/prisma/client.js";
import type { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash } from "./credentials.js";

export function candidateKey(identity: { issuer: string; subject: string }) {
  return credentialHash(JSON.stringify([identity.issuer, identity.subject]));
}

export async function retrySerializableTransaction<T>(
  database: Database,
  operation: (tx: Prisma.TransactionClient) => Promise<T>,
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await database.$transaction(operation, {
        isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
      });
    } catch (error) {
      const knownConflict =
        error instanceof Prisma.PrismaClientKnownRequestError &&
        (error.code === "P2002" ||
          error.code === "P2034" ||
          (error.code === "P2010" && ["40001", "40P01"].includes(String(error.meta?.code))));
      // The PostgreSQL adapter can expose a commit conflict directly.
      const cause =
        error instanceof Error && error.name === "DriverAdapterError" ? error.cause : undefined;
      const commitConflict =
        typeof cause === "object" &&
        cause !== null &&
        "kind" in cause &&
        cause.kind === "TransactionWriteConflict";
      if (!knownConflict && !commitConflict) throw error;
      await new Promise((resolve) => setTimeout(resolve, 2 ** attempt));
    }
  }
  throw new ApiError("UNAVAILABLE");
}

export function invalidateCandidate(
  tx: Prisma.TransactionClient,
  key: string,
  now: Date,
  except?: string,
) {
  return tx.pendingSignInLink.updateMany({
    where: {
      candidateKey: key,
      status: "pending",
      expiresAt: { gt: now },
      ...(except && { id: { not: except } }),
    },
    data: { status: "conflict", issuer: null, subject: null },
  });
}

export async function identityIsBlocked(
  tx: Prisma.TransactionClient,
  key: string,
  challengeCreatedAt: Date,
) {
  const guard = await tx.identityDeletionGuard.findUnique({
    where: { candidateKey: key },
    select: { releasedAt: true },
  });
  return guard !== null && (guard.releasedAt === null || challengeCreatedAt <= guard.releasedAt);
}
