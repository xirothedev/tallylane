import { and } from "@prisma/orm-postgres/orm-client";
import type { OrmClient } from "../prisma/types.js";
import { ApiError } from "../http/api-error.filter.js";

export async function requireVerifiedSupport(
  orm: OrmClient,
  accountId: string,
  target: { id: string } | { reference: string },
  now: Date,
) {
  const request = await orm.public.DeletionSupportRequest.where({
    ...target,
    accountId,
    status: "open",
  })
    .where((r) =>
      and(
        r.expiresAt.gt(now),
        r.verificationExpiresAt.gt(now),
        r.originalUnavailableDeclaredAt.isNotNull(),
      ),
    )
    .select("id", "bindingId", "verificationExpiresAt")
    .first();
  if (!request || !request.verificationExpiresAt) throw new ApiError("NOT_FOUND");
  return request;
}
