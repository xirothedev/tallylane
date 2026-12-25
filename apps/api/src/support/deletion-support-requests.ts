import { Inject, Injectable } from "@nestjs/common";
import { and, or, type ModelAccessor } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Contract, Models } from "../prisma/contract.d.js";
type DeletionSupportRequest = Scalars<Models.public_DeletionSupportRequest>;
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import type { OpenSupportRequest, SupportRequest } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { ProtectedProofs, requireCurrentSession } from "../identity/protected-proofs.js";

const caseOpenDuration = 7 * 24 * 60 * 60 * 1_000;
export const closedCaseRetention = 7 * 24 * 60 * 60 * 1_000;

export function visibleSupportCases(now: Date) {
  const cutoff = new Date(now.getTime() - closedCaseRetention);
  return (c: ModelAccessor<Contract, "DeletionSupportRequest", "public">) =>
    and(
      c.account.some((a) => a.deletionConfirmedAt.isNull()),
      or(
        and(c.status.eq("open"), c.expiresAt.gt(cutoff)),
        and(c.status.neq("open"), c.closedAt.gt(cutoff)),
      ),
    );
}

type CaseFields = Pick<DeletionSupportRequest, "status" | "openedAt" | "expiresAt" | "closedAt">;

export function supportCaseDates(
  request: CaseFields,
  now: Date,
): Omit<SupportRequest, "reference"> {
  const expired = request.status === "open" && request.expiresAt <= now;
  const status = request.status === "denied" ? "canceled" : request.status;
  return {
    status: expired ? "expired" : status,
    openedAt: request.openedAt.toISOString(),
    expiresAt: request.expiresAt.toISOString(),
    closedAt: (expired ? request.expiresAt : request.closedAt)?.toISOString() ?? null,
  };
}

function customerCase(request: CaseFields & { reference: string }, now: Date): SupportRequest {
  return { reference: request.reference, ...supportCaseDates(request, now) };
}

const customerCaseSelect = ["reference", "status", "openedAt", "expiresAt", "closedAt"] as const;

@Injectable()
export class DeletionSupportRequests {
  constructor(
    private readonly database: Database,
    private readonly proofs: ProtectedProofs,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async open(session: SessionPrincipal, input: OpenSupportRequest) {
    const proof = await this.proofs.verify(session, input, "support_deletion_open");
    const bindingId = proof.challenge.targetId;
    if (!bindingId) throw new ApiError("UNAUTHORIZED");
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.lockActiveAccount(tx, session.accountId);
      await this.proofs.consume(tx, session, proof, now);
      const existing = await tx.orm.public.DeletionSupportRequest.select(
        "id",
        ...customerCaseSelect,
      )
        .where({ accountId: session.accountId, status: "open" })
        .first();
      if (existing && existing.expiresAt > now) {
        return { created: false, request: customerCase(existing, now) };
      }
      if (existing) {
        {
          const required2 = await tx.orm.public.DeletionSupportRequest.where({
            id: existing.id,
            status: "open",
          })
            .where((r) => r.expiresAt.lte(now))
            .updateFirst({ status: "expired", closedAt: existing.expiresAt });
          if (required2 === null) throw new Error("Record not found");
        }
      }
      const request = await tx.orm.public.DeletionSupportRequest.select(
        ...customerCaseSelect,
      ).create({
        accountId: session.accountId,
        bindingId,
        provider: proof.challenge.provider,
        openedAt: now,
        expiresAt: new Date(now.getTime() + caseOpenDuration),
        originalUnavailableDeclaredAt: now,
      });
      return { created: true, request: customerCase(request, now) };
    });
  }

  async status(session: SessionPrincipal, reference?: string) {
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.orm.public.DeletionSupportRequest.select(...customerCaseSelect)
        .where({ accountId: session.accountId })
        .where((r) =>
          reference
            ? and(r.reference.eq(reference), visibleSupportCases(now)(r))
            : and(r.status.eq("open"), r.expiresAt.gt(now)),
        )
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      return customerCase(request, now);
    });
  }

  async verification(session: SessionPrincipal, reference: string) {
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.orm.public.DeletionSupportRequest.select(
        ...customerCaseSelect,
        "verificationExpiresAt",
      )
        .where({ accountId: session.accountId, reference })
        .where(visibleSupportCases(now))
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      if (request.status === "denied") return { status: "denied", expiresAt: null };
      if (request.status !== "open" || request.expiresAt <= now) {
        return { status: "closed", expiresAt: null };
      }
      if (!request.verificationExpiresAt) return { status: "awaiting_review", expiresAt: null };
      return {
        status: request.verificationExpiresAt > now ? "verified" : "expired",
        expiresAt: request.verificationExpiresAt.toISOString(),
      };
    });
  }

  async cancel(session: SessionPrincipal, reference: string) {
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.orm.public.DeletionSupportRequest.select("id", "status", "expiresAt")
        .where({ accountId: session.accountId, reference })
        .where(visibleSupportCases(now))
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      if (request.status === "open" && request.expiresAt > now) {
        {
          const required1 = await tx.orm.public.DeletionSupportRequest.where({
            id: request.id,
            status: "open",
          })
            .where((r) => r.expiresAt.gt(now))
            .updateFirst({ status: "canceled", closedAt: now });
          if (required1 === null) throw new Error("Record not found");
        }
      }
    });
  }

  private async lockActiveAccount(tx: PostgresTransactionContext<Contract>, accountId: string) {
    const rows = await tx.orm.public.AppAccount.where((a) =>
      and(a.id.eq(accountId), a.deletionConfirmedAt.isNull()),
    )
      .forShare()
      .select("id")
      .first();
    if (!rows) throw new ApiError("UNAUTHORIZED");
  }
}
