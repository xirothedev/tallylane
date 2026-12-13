import { Inject, Injectable } from "@nestjs/common";
import type { DeletionSupportRequest, Prisma } from "../generated/prisma/client.js";
import type { OpenSupportRequest, SupportRequest } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { ProtectedProofs, requireCurrentSession } from "../identity/protected-proofs.js";

const caseOpenDuration = 7 * 24 * 60 * 60 * 1_000;
export const closedCaseRetention = 7 * 24 * 60 * 60 * 1_000;

export function visibleSupportCases(now: Date): Prisma.DeletionSupportRequestWhereInput {
  const cutoff = new Date(now.getTime() - closedCaseRetention);
  return {
    account: { deletionConfirmedAt: null },
    OR: [
      { status: "open", expiresAt: { gt: cutoff } },
      { status: { not: "open" }, closedAt: { gt: cutoff } },
    ],
  };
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

const customerCaseSelect = {
  reference: true,
  status: true,
  openedAt: true,
  expiresAt: true,
  closedAt: true,
} as const;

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
      const existing = await tx.deletionSupportRequest.findFirst({
        where: { accountId: session.accountId, status: "open" },
        select: { ...customerCaseSelect, id: true },
      });
      if (existing && existing.expiresAt > now) {
        return { created: false, request: customerCase(existing, now) };
      }
      if (existing) {
        await tx.deletionSupportRequest.update({
          where: { id: existing.id, status: "open", expiresAt: { lte: now } },
          data: { status: "expired", closedAt: existing.expiresAt },
        });
      }
      const request = await tx.deletionSupportRequest.create({
        data: {
          accountId: session.accountId,
          bindingId,
          provider: proof.challenge.provider,
          openedAt: now,
          expiresAt: new Date(now.getTime() + caseOpenDuration),
          originalUnavailableDeclaredAt: now,
        },
        select: customerCaseSelect,
      });
      return { created: true, request: customerCase(request, now) };
    });
  }

  async status(session: SessionPrincipal, reference?: string) {
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.deletionSupportRequest.findFirst({
        where: {
          accountId: session.accountId,
          ...(reference
            ? { reference, ...visibleSupportCases(now) }
            : { status: "open", expiresAt: { gt: now } }),
        },
        select: customerCaseSelect,
      });
      if (!request) throw new ApiError("NOT_FOUND");
      return customerCase(request, now);
    });
  }

  async verification(session: SessionPrincipal, reference: string) {
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.deletionSupportRequest.findFirst({
        where: { accountId: session.accountId, reference, ...visibleSupportCases(now) },
        select: { ...customerCaseSelect, verificationExpiresAt: true },
      });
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
      await requireCurrentSession(tx, session, now);
      await this.lockActiveAccount(tx, session.accountId);
      const request = await tx.deletionSupportRequest.findFirst({
        where: { accountId: session.accountId, reference, ...visibleSupportCases(now) },
        select: { id: true, status: true, expiresAt: true },
      });
      if (!request) throw new ApiError("NOT_FOUND");
      if (request.status === "open" && request.expiresAt > now) {
        await tx.deletionSupportRequest.update({
          where: { id: request.id, status: "open", expiresAt: { gt: now } },
          data: { status: "canceled", closedAt: now },
        });
      }
    });
  }

  private async lockActiveAccount(tx: Prisma.TransactionClient, accountId: string) {
    const rows = await tx.$queryRaw<{ id: string }[]>`
      SELECT id FROM ${this.database.table("AppAccount")}
      WHERE id = ${accountId}::uuid AND "deletionConfirmedAt" IS NULL
      FOR SHARE
    `;
    if (!rows.length) throw new ApiError("UNAUTHORIZED");
  }
}
