import { Inject, Injectable } from "@nestjs/common";
import type { DeletionRequest, DeletionStep, Prisma } from "../generated/prisma/client.js";
import type { ApprovalRequest, DeletionStatus, PrepareDeletionRequest } from "@tallylane/contracts";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash, newCredential } from "../identity/credentials.js";
import {
  candidateKey,
  retrySerializableTransaction,
  invalidateCandidate,
} from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { requireVerifiedSupport } from "../support/verified-support.js";
import { ProtectedProofs, requireCurrentSession } from "../identity/protected-proofs.js";

const preparationDuration = 15 * 60_000;
export const receiptDuration = 30 * 86_400_000;
export const cleanupKinds = ["provider_access", "hosted_storage", "account_data"] as const;

function deletionStatus(request: DeletionRequest & { steps: DeletionStep[] }): DeletionStatus {
  const steps = request.steps.map(({ kind, state }) => ({
    kind,
    status: state === "failed" || state === "completed" ? state : ("pending" as const),
  }));
  let status: DeletionStatus["status"] = "pending";
  if (!request.confirmedAt) status = "awaiting_confirmation";
  else if (request.completedAt) status = "completed";
  else if (steps.some((step) => step.status === "failed")) status = "failed";
  return { id: request.id, status, steps };
}

export async function fenceAccount(
  tx: Prisma.TransactionClient,
  requestId: string,
  accountId: string,
  now: Date,
) {
  const bindings = await tx.signInIdentity.findMany({
    where: { accountId },
    select: { issuer: true, subject: true },
  });
  if (bindings.length === 0) throw new ApiError("NOT_FOUND");
  await tx.appAccount.update({ where: { id: accountId }, data: { deletionConfirmedAt: now } });
  await tx.appSession.updateMany({
    where: { accountId, revokedAt: null },
    data: { revokedAt: now },
  });
  for (const binding of bindings) {
    const key = await candidateKey(binding);
    await fenceIdentity(tx, requestId, key, now);
  }
  await queueCleanup(tx, requestId, now);
  const pendingUpload = await tx.hostedVersion.findFirst({
    where: { accountId, writingUntil: { gt: now } },
    orderBy: { writingUntil: "desc" },
    select: { writingUntil: true },
  });
  if (pendingUpload?.writingUntil) {
    await tx.deletionStep.updateMany({
      where: { requestId, kind: "hosted_storage", state: "queued" },
      data: { nextAttemptAt: pendingUpload.writingUntil },
    });
  }
}

export async function queueCleanup(tx: Prisma.TransactionClient, requestId: string, now: Date) {
  await tx.deletionStep.createMany({
    data: cleanupKinds.map((kind) => ({ requestId, kind, nextAttemptAt: now })),
    skipDuplicates: true,
  });
}

export async function fenceIdentity(
  tx: Prisma.TransactionClient,
  requestId: string,
  key: string,
  now: Date,
) {
  await tx.identityDeletionGuard.upsert({
    where: { candidateKey: key },
    create: { candidateKey: key, requestId },
    update: { requestId, releasedAt: null },
  });
  await invalidateCandidate(tx, key, now);
}

@Injectable()
export class AccountDeletions {
  constructor(
    private readonly database: Database,
    private readonly proofs: ProtectedProofs,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
  ) {}

  async prepare(session: SessionPrincipal, input: PrepareDeletionRequest) {
    this.requireCleanupAvailability();
    const receipt = newCredential();
    const receiptHash = await credentialHash(receipt);
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx, session, now);
      const support = input.supportReference
        ? await requireVerifiedSupport(
            tx,
            session.accountId,
            { reference: input.supportReference },
            now,
          )
        : null;
      const existing = await tx.deletionRequest.findUnique({
        where: { accountId: session.accountId },
      });
      if (existing?.confirmedAt || (existing && existing.expiresAt > now && !input.replace)) {
        throw new ApiError("CONFLICT");
      }
      if (existing) {
        await tx.protectedChallenge.deleteMany({
          where: {
            accountId: session.accountId,
            intent: { in: ["deletion_confirm", "support_deletion_confirm"] },
            targetId: existing.id,
          },
        });
        await tx.deletionRequest.delete({ where: { id: existing.id } });
      }
      const expiresAt = new Date(
        Math.min(
          now.getTime() + preparationDuration,
          support?.verificationExpiresAt?.getTime() ?? Infinity,
        ),
      );
      const request = await tx.deletionRequest.create({
        data: { accountId: session.accountId, supportCaseId: support?.id, receiptHash, expiresAt },
      });
      return { id: request.id, receipt, expiresAt: expiresAt.toISOString() };
    });
  }

  async confirm(session: SessionPrincipal, id: string, input: ApprovalRequest) {
    this.requireCleanupAvailability();
    const prepared = await this.database.deletionRequest.findFirst({
      where: { id, accountId: session.accountId },
      select: { supportCaseId: true },
    });
    const intent = prepared?.supportCaseId ? "support_deletion_confirm" : "deletion_confirm";
    const proof = await this.proofs.verify(session, input, intent, id);
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const request = await tx.deletionRequest.findFirst({
        where: { id, accountId: session.accountId, confirmedAt: null, expiresAt: { gt: now } },
      });
      if (!request) throw new ApiError("NOT_FOUND");
      await tx.deletionRequest.update({
        where: { id },
        data: { confirmedAt: now, expiresAt: new Date(now.getTime() + receiptDuration) },
      });
      await fenceAccount(tx, id, session.accountId, now);
      return {
        id,
        status: "pending",
        steps: cleanupKinds.map((kind) => ({ kind, status: "pending" })),
      };
    });
  }

  private requireCleanupAvailability() {
    if (!this.config.SYNTHETIC_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
  }

  async status(id: string, receipt: string) {
    const receiptHash = await credentialHash(receipt);
    const request = await this.database.deletionRequest.findFirst({
      where: { id, receiptHash, expiresAt: { gt: this.clock() } },
      include: { steps: { orderBy: { kind: "asc" } } },
    });
    if (!request) throw new ApiError("UNAUTHORIZED");
    return deletionStatus(request);
  }
}
