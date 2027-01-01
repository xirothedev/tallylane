import { Inject, Injectable } from "@nestjs/common";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Models } from "../prisma/contract.d.js";
type DeletionRequest = Scalars<Models.public_DeletionRequest>;
type DeletionStep = Scalars<Models.public_DeletionStep>;
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import type { Contract } from "../prisma/contract.d.js";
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
import { DeletionWorker } from "./deletion-worker.js";

const preparationDuration = 15 * 60_000;
export const receiptDuration = 30 * 86_400_000;
export const cleanupKinds = ["provider_access", "hosted_storage", "account_data"] as const;

function deletionStatus(
  request: DeletionRequest & { deletionSteps: DeletionStep[] },
): DeletionStatus {
  const steps = request.deletionSteps.map(({ kind, state }) => ({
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
  tx: PostgresTransactionContext<Contract>,
  requestId: string,
  accountId: string,
  now: Date,
) {
  const bindings = await tx.orm.public.SignInIdentity.where({ accountId })
    .select("issuer", "subject")
    .all();
  if (bindings.length === 0) throw new ApiError("NOT_FOUND");
  {
    const required3 = await tx.orm.public.AppAccount.where({ id: accountId }).updateFirst({
      deletionConfirmedAt: now,
    });
    if (required3 === null) throw new Error("Record not found");
  }
  await tx.orm.public.AppSession.where({ accountId, revokedAt: null }).updateAndCount({
    revokedAt: now,
  });
  for (const binding of bindings) {
    const key = await candidateKey(binding);
    await fenceIdentity(tx, requestId, key, now);
  }
  await queueCleanup(tx, requestId, now);
  const pendingUpload = await tx.orm.public.HostedVersion.where({ accountId })
    .where((v) => v.writingUntil.gt(now))
    .orderBy((v) => v.writingUntil.desc())
    .select("writingUntil")
    .first();
  if (pendingUpload?.writingUntil) {
    await tx.orm.public.DeletionStep.where({
      requestId,
      kind: "hosted_storage",
      state: "queued",
    }).updateAndCount({ nextAttemptAt: pendingUpload.writingUntil });
  }
}

export async function queueCleanup(
  tx: PostgresTransactionContext<Contract>,
  requestId: string,
  now: Date,
) {
  await tx.orm.public.DeletionStep.createAll(
    cleanupKinds.map((kind) => ({ requestId, kind, nextAttemptAt: now })),
    { onConflict: "skip", conflictOn: ["requestId", "kind"] },
  );
}

export async function fenceIdentity(
  tx: PostgresTransactionContext<Contract>,
  requestId: string,
  key: string,
  now: Date,
) {
  await tx.orm.public.IdentityDeletionGuard.upsert({
    create: { candidateKey: key, requestId },
    update: { requestId, releasedAt: null },
  });
  await invalidateCandidate(tx.orm, key, now);
}

@Injectable()
export class AccountDeletions {
  constructor(
    private readonly database: Database,
    private readonly proofs: ProtectedProofs,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    private readonly worker: DeletionWorker,
  ) {}

  async prepare(session: SessionPrincipal, input: PrepareDeletionRequest) {
    const receipt = newCredential();
    const receiptHash = await credentialHash(receipt);
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      const support = input.supportReference
        ? await requireVerifiedSupport(
            tx.orm,
            session.accountId,
            { reference: input.supportReference },
            now,
          )
        : null;
      const existing = await tx.orm.public.DeletionRequest.where({
        accountId: session.accountId,
      }).first();
      if (existing?.confirmedAt || (existing && existing.expiresAt > now && !input.replace)) {
        throw new ApiError("CONFLICT");
      }
      if (existing) {
        await tx.orm.public.ProtectedChallenge.where({
          accountId: session.accountId,
          targetId: existing.id,
        })
          .where((c) => c.intent.in(["deletion_confirm", "support_deletion_confirm"]))
          .deleteAll();
        {
          const required2 = await tx.orm.public.DeletionRequest.where({
            id: existing.id,
          }).deleteFirst();
          if (required2 === null) throw new Error("Record not found");
        }
      }
      const expiresAt = new Date(
        Math.min(
          now.getTime() + preparationDuration,
          support?.verificationExpiresAt?.getTime() ?? Infinity,
        ),
      );
      const request = await tx.orm.public.DeletionRequest.create({
        accountId: session.accountId,
        supportCaseId: support?.id,
        receiptHash,
        expiresAt,
      });
      return { id: request.id, receipt, expiresAt: expiresAt.toISOString() };
    });
  }

  async confirm(session: SessionPrincipal, id: string, input: ApprovalRequest) {
    const prepared = await this.database.orm.public.DeletionRequest.select("supportCaseId")
      .where({ id, accountId: session.accountId })
      .first();
    const intent = prepared?.supportCaseId ? "support_deletion_confirm" : "deletion_confirm";
    const proof = await this.proofs.verify(session, input, intent, id);
    const confirmed = await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const request = await tx.orm.public.DeletionRequest.where({
        id,
        accountId: session.accountId,
        confirmedAt: null,
      })
        .where((r) => r.expiresAt.gt(now))
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      {
        const required1 = await tx.orm.public.DeletionRequest.where({ id }).updateFirst({
          confirmedAt: now,
          expiresAt: new Date(now.getTime() + receiptDuration),
        });
        if (required1 === null) throw new Error("Record not found");
      }
      await fenceAccount(tx, id, session.accountId, now);
      return {
        id,
        status: "pending" as const,
        steps: cleanupKinds.map((kind) => ({ kind, status: "pending" as const })),
      };
    });
    // Local synthetic fixtures step the worker themselves.
    if (this.config.SYNTHETIC_PROOF_SECRET) return confirmed;
    // The confirmation is committed: a failed cleanup is retried later, not reported as refused.
    await this.worker.drain(id).catch(() => {
      console.error(JSON.stringify({ event: "deletion_worker_unavailable" }));
    });
    const request = await this.database.orm.public.DeletionRequest.where({ id })
      .include("deletionSteps", (s) => s.orderBy((s) => s.kind.asc()))
      .first();
    return request ? deletionStatus(request) : confirmed;
  }

  async status(id: string, receipt: string) {
    const receiptHash = await credentialHash(receipt);
    const request = await this.database.orm.public.DeletionRequest.where({ id, receiptHash })
      .where((r) => r.expiresAt.gt(this.clock()))
      .include("deletionSteps", (s) => s.orderBy((s) => s.kind.asc()))
      .first();
    if (!request) throw new ApiError("UNAUTHORIZED");
    return deletionStatus(request);
  }
}
