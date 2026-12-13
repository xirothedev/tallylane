import { Prisma } from "@prisma/client";
import type { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash } from "./credentials.js";

export function candidateKey(identity: { issuer: string; subject: string }) {
  return credentialHash(JSON.stringify([identity.issuer, identity.subject]));
}

export async function identityTransaction<T>(
  database: Database,
  operation: (tx: Prisma.TransactionClient) => Promise<T>,
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    try {
      return await database.$transaction(operation, {
        isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
      });
    } catch (error) {
      if (
        !(error instanceof Prisma.PrismaClientKnownRequestError) ||
        (error.code !== "P2002" && error.code !== "P2034")
      ) {
        throw error;
      }
    }
  }
  throw new ApiError("UNAVAILABLE");
}

export function invalidateCandidate(tx: Prisma.TransactionClient, key: string, except?: string) {
  return tx.pendingSignInLink.updateMany({
    where: { candidateKey: key, status: "pending", ...(except && { id: { not: except } }) },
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
