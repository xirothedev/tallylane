import { Inject, Injectable } from "@nestjs/common";
import type { Prisma, ProtectedChallenge, ProtectedIntent } from "../generated/prisma/client.js";
import type { ExchangeRequest, ProtectedChallengeRequest } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { newCredential } from "./credentials.js";
import type { SessionPrincipal } from "./identity.service.js";
import { requireVerifiedSupport } from "../support/verified-support.js";
import { ProviderProofVerifier } from "./provider-proof.js";

function approvalBinding(intent: ProtectedIntent, targetId: string | null) {
  if (intent !== "support_deletion_open") return { original: true };
  if (!targetId) throw new ApiError("UNAUTHORIZED");
  return { id: targetId, original: false };
}

export async function requireCurrentSession(
  tx: Prisma.TransactionClient,
  session: SessionPrincipal,
  now: Date,
) {
  const active = await tx.appSession.findFirst({
    where: {
      ...session,
      revokedAt: null,
      identityId: { not: null },
      accessExpiresAt: { gt: now },
      account: { deletionConfirmedAt: null },
    },
    select: { id: true },
  });
  if (!active) throw new ApiError("UNAUTHORIZED");
}

@Injectable()
export class ProtectedProofs {
  constructor(
    private readonly database: Database,
    private readonly verifier: ProviderProofVerifier,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async challenge(session: SessionPrincipal, input: ProtectedChallengeRequest) {
    await this.verifier.requireEnabled(input.provider);
    const targetId = "targetId" in input ? input.targetId : null;
    const now = this.clock();
    const expiresAt = new Date(now.getTime() + 120_000);
    return this.database.$transaction(async (tx) => {
      await requireCurrentSession(tx, session, now);
      if (targetId) {
        const forSupport = input.intent === "support_deletion_open";
        if (!forSupport && input.intent !== "support_deletion_confirm") {
          await this.requireTarget(tx, session.accountId, input.intent, targetId);
        }
        const approver = await tx.signInIdentity.findFirst({
          where: {
            accountId: session.accountId,
            provider: input.provider,
            ...(await this.approvalBinding(tx, session.accountId, input.intent, targetId, now)),
          },
          select: { id: true },
        });
        if (!approver) throw new ApiError(forSupport ? "NOT_FOUND" : "UNAUTHORIZED");
      }
      const result = await tx.protectedChallenge.create({
        data: {
          provider: input.provider,
          intent: input.intent,
          targetId,
          accountId: session.accountId,
          nonce: newCredential(),
          createdAt: now,
          expiresAt,
        },
      });
      return {
        challengeId: result.id,
        nonce: result.nonce,
        expiresAt: result.expiresAt.toISOString(),
      };
    });
  }

  private async approvalBinding(
    tx: Prisma.TransactionClient,
    accountId: string,
    intent: ProtectedIntent,
    targetId: string | null,
    now: Date,
  ) {
    if (intent !== "support_deletion_confirm") return approvalBinding(intent, targetId);
    if (!targetId) throw new ApiError("UNAUTHORIZED");
    const deletion = await tx.deletionRequest.findFirst({
      where: { id: targetId, accountId, confirmedAt: null, expiresAt: { gt: now } },
      select: { supportCaseId: true },
    });
    if (!deletion?.supportCaseId) throw new ApiError("NOT_FOUND");
    const support = await requireVerifiedSupport(
      tx,
      accountId,
      { id: deletion.supportCaseId },
      now,
    );
    return { id: support.bindingId, original: false };
  }

  private async requireTarget(
    tx: Prisma.TransactionClient,
    accountId: string,
    intent: ProtectedIntent,
    id: string,
  ) {
    let target;
    if (intent === "link_confirm") {
      target = await tx.pendingSignInLink.findFirst({
        where: { id, accountId },
        select: { id: true },
      });
    } else if (intent === "unlink") {
      target = await tx.signInIdentity.findFirst({
        where: { id, accountId, original: false },
        select: { id: true },
      });
    } else if (intent === "deletion_confirm") {
      target = await tx.deletionRequest.findFirst({
        where: {
          id,
          accountId,
          supportCaseId: null,
          confirmedAt: null,
          expiresAt: { gt: this.clock() },
        },
        select: { id: true },
      });
    }
    if (!target) throw new ApiError("NOT_FOUND");
  }

  async verify(
    session: SessionPrincipal,
    input: ExchangeRequest,
    intent: ProtectedIntent,
    targetId?: string | null,
  ) {
    const now = this.clock();
    const challenge = await this.database.protectedChallenge.findFirst({
      where: {
        id: input.challengeId,
        accountId: session.accountId,
        intent,
        targetId,
        consumedAt: null,
        expiresAt: { gt: now },
      },
    });
    if (!challenge) throw new ApiError("UNAUTHORIZED");
    const identity = await this.verifier.verify(input.proof, challenge, now);
    return { challenge, identity };
  }

  async consume(
    tx: Prisma.TransactionClient,
    session: SessionPrincipal,
    proof: { challenge: ProtectedChallenge; identity: { issuer: string; subject: string } },
    now: Date,
  ) {
    await requireCurrentSession(tx, session, now);
    if (proof.challenge.intent !== "link_candidate") {
      const approver = await tx.signInIdentity.findFirst({
        where: {
          accountId: session.accountId,
          ...proof.identity,
          ...(await this.approvalBinding(
            tx,
            session.accountId,
            proof.challenge.intent,
            proof.challenge.targetId,
            now,
          )),
        },
        select: { id: true },
      });
      if (!approver) throw new ApiError("UNAUTHORIZED");
    }
    const changed = await tx.protectedChallenge.updateMany({
      where: { id: proof.challenge.id, consumedAt: null, expiresAt: { gt: now } },
      data: { consumedAt: now },
    });
    if (changed.count !== 1) throw new ApiError("UNAUTHORIZED");
  }
}
