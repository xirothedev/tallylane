import { and } from "@prisma/orm-postgres/orm-client";
import type { PostgresClient, PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import { ApiError } from "../http/api-error.filter.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { requireCurrentSession } from "../identity/protected-proofs.js";
import type { Contract } from "../prisma/contract.d.js";

/** Serializes one account's writes, which also keeps its quota checks exact. */
export async function lockAccount(
  tx: PostgresTransactionContext<Contract>,
  session: SessionPrincipal,
  now: Date,
) {
  await requireCurrentSession(tx.orm as PostgresClient<Contract>["orm"], session, now);
  const locked = await tx.orm.public.AppAccount.where((account) =>
    and(account.id.eq(session.accountId), account.deletionConfirmedAt.isNull()),
  )
    .forUpdate()
    .select("id")
    .first();
  if (!locked) throw new ApiError("UNAUTHORIZED");
}
