import { Inject, Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
import type { db } from "../prisma/db.js";
type ProtectedIntent = typeof db.nativeEnums.public.ProtectedIntent.Value;
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Contract, Models } from "../prisma/contract.d.js";
type ProtectedChallenge = Scalars<Models.public_ProtectedChallenge>;
import type { PostgresClient } from "@prisma/orm-postgres/runtime";
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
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
  orm: PostgresClient<Contract>["orm"],
  session: SessionPrincipal,
  now: Date,
) {
  const active = await orm.public.AppSession.where({ ...session, revokedAt: null })
    .where((s) =>
      and(
        s.identityId.isNotNull(),
        s.accessExpiresAt.gt(now),
        s.account.some((a) => a.deletionConfirmedAt.isNull()),
      ),
    )
    .select("id")
    .first();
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
    return this.database.client.transaction(async (tx) => {
      await requireCurrentSession(tx.orm, session, now);
      if (targetId) {
        const forSupport = input.intent === "support_deletion_open";
        if (!forSupport && input.intent !== "support_deletion_confirm") {
          await this.requireTarget(tx, session.accountId, input.intent, targetId);
        }
        const binding = await this.approvalBinding(
          tx,
          session.accountId,
          input.intent,
          targetId,
          now,
        );
        const approver = await tx.orm.public.SignInIdentity.where({
          accountId: session.accountId,
          provider: input.provider,
        })
          .where((i) =>
            and(
              i.original.eq(binding.original),
              ...(binding.id !== undefined ? [i.id.eq(binding.id)] : []),
            ),
          )
          .select("id")
          .first();
        if (!approver) throw new ApiError(forSupport ? "NOT_FOUND" : "UNAUTHORIZED");
      }
      const result = await tx.orm.public.ProtectedChallenge.create({
        provider: input.provider,
        intent: input.intent,
        targetId,
        accountId: session.accountId,
        nonce: newCredential(),
        createdAt: now,
        expiresAt,
      });
      return {
        challengeId: result.id,
        nonce: result.nonce,
        expiresAt: result.expiresAt.toISOString(),
      };
    });
  }

  private async approvalBinding(
    tx: PostgresTransactionContext<Contract>,
    accountId: string,
    intent: ProtectedIntent,
    targetId: string | null,
    now: Date,
  ) {
    if (intent !== "support_deletion_confirm") return approvalBinding(intent, targetId);
    if (!targetId) throw new ApiError("UNAUTHORIZED");
    const deletion = await tx.orm.public.DeletionRequest.select("supportCaseId")
      .where((r) =>
        and(
          r.id.eq(targetId),
          r.accountId.eq(accountId),
          r.confirmedAt.isNull(),
          r.expiresAt.gt(now),
        ),
      )
      .first();
    if (!deletion?.supportCaseId) throw new ApiError("NOT_FOUND");
    const support = await requireVerifiedSupport(
      tx.orm,
      accountId,
      { id: deletion.supportCaseId },
      now,
    );
    return { id: support.bindingId, original: false };
  }

  private async requireTarget(
    tx: PostgresTransactionContext<Contract>,
    accountId: string,
    intent: ProtectedIntent,
    id: string,
  ) {
    let target;
    if (intent === "link_confirm") {
      target = await tx.orm.public.PendingSignInLink.where({ id, accountId }).select("id").first();
    } else if (intent === "unlink") {
      target = await tx.orm.public.SignInIdentity.where({ id, accountId, original: false })
        .select("id")
        .first();
    } else if (intent === "deletion_confirm") {
      target = await tx.orm.public.DeletionRequest.where({
        id,
        accountId,
        supportCaseId: null,
        confirmedAt: null,
      })
        .where((r) => r.expiresAt.gt(this.clock()))
        .select("id")
        .first();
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
    const challenge = await this.database.orm.public.ProtectedChallenge.where({
      id: input.challengeId,
      accountId: session.accountId,
      intent,
      consumedAt: null,
    })
      .with((q) => targetId !== undefined && q.where((c) => c.targetId.eq(targetId)))
      .where((c) => c.expiresAt.gt(now))
      .first();
    if (!challenge) throw new ApiError("UNAUTHORIZED");
    const identity = await this.verifier.verify(input.proof, challenge, now);
    return { challenge, identity };
  }

  async consume(
    tx: PostgresTransactionContext<Contract>,
    session: SessionPrincipal,
    proof: { challenge: ProtectedChallenge; identity: { issuer: string; subject: string } },
    now: Date,
  ) {
    await requireCurrentSession(tx.orm, session, now);
    if (proof.challenge.intent !== "link_candidate") {
      const binding = await this.approvalBinding(
        tx,
        session.accountId,
        proof.challenge.intent,
        proof.challenge.targetId,
        now,
      );
      const approver = await tx.orm.public.SignInIdentity.where({
        accountId: session.accountId,
        issuer: proof.identity.issuer,
        subject: proof.identity.subject,
      })
        .where((i) =>
          and(
            i.original.eq(binding.original),
            ...(binding.id !== undefined ? [i.id.eq(binding.id)] : []),
          ),
        )
        .select("id")
        .first();
      if (!approver) throw new ApiError("UNAUTHORIZED");
    }
    const changed = await tx.orm.public.ProtectedChallenge.where({
      id: proof.challenge.id,
      consumedAt: null,
    })
      .where((c) => c.expiresAt.gt(now))
      .updateAndCount({ consumedAt: now });
    if (changed !== 1) throw new ApiError("UNAUTHORIZED");
  }
}
