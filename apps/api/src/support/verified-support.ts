import type { Prisma } from "../generated/prisma/client.js";
import { ApiError } from "../http/api-error.filter.js";

export async function requireVerifiedSupport(
  tx: Prisma.TransactionClient,
  accountId: string,
  target: { id: string } | { reference: string },
  now: Date,
) {
  const request = await tx.deletionSupportRequest.findFirst({
    where: {
      ...target,
      accountId,
      status: "open",
      expiresAt: { gt: now },
      verificationExpiresAt: { gt: now },
      originalUnavailableDeclaredAt: { not: null },
    },
    select: { id: true, bindingId: true, verificationExpiresAt: true },
  });
  if (!request || !request.verificationExpiresAt) throw new ApiError("NOT_FOUND");
  return request;
}
