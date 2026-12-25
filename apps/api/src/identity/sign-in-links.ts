import { Inject, Injectable } from "@nestjs/common";
import { and, or } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Models } from "../prisma/contract.d.js";
type PendingSignInLink = Scalars<Models.public_PendingSignInLink>;
import type { ApprovalRequest, ExchangeRequest, LinkResponse } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import type { SessionPrincipal } from "./identity.service.js";
import {
  candidateKey,
  retrySerializableTransaction,
  invalidateCandidate,
  identityIsBlocked,
} from "./identity-transaction.js";
import { ProtectedProofs, requireCurrentSession } from "./protected-proofs.js";

function linkResponse(link: PendingSignInLink, now: Date): LinkResponse {
  const { id, provider, expiresAt } = link;
  const status = link.status === "pending" && expiresAt <= now ? "expired" : link.status;
  return { id, provider, status, expiresAt: expiresAt.toISOString() };
}

@Injectable()
export class SignInLinks {
  constructor(
    private readonly database: Database,
    private readonly proofs: ProtectedProofs,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async propose(session: SessionPrincipal, input: ExchangeRequest) {
    const proof = await this.proofs.verify(session, input, "link_candidate", null);
    const { accountId } = session;
    const { provider } = proof.challenge;
    const key = await candidateKey(proof.identity);
    const result = await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const existing = await tx.orm.public.SignInIdentity.where((i) =>
        or(
          and(i.accountId.eq(accountId), i.provider.eq(provider)),
          and(i.issuer.eq(proof.identity.issuer), i.subject.eq(proof.identity.subject)),
        ),
      )
        .select("id")
        .first();
      if (existing || (await identityIsBlocked(tx.orm, key, proof.challenge.createdAt)))
        return null;
      await tx.orm.public.PendingSignInLink.where({ accountId, provider, status: "pending" })
        .where((l) => l.expiresAt.lte(now))
        .updateAndCount({ status: "expired", issuer: null, subject: null });
      const pending = await tx.orm.public.PendingSignInLink.where({
        accountId,
        provider,
        status: "pending",
      })
        .select("id")
        .first();
      if (pending) return null;
      const link = await tx.orm.public.PendingSignInLink.create({
        accountId,
        provider,
        candidateKey: key,
        ...proof.identity,
        expiresAt: new Date(now.getTime() + 900_000),
      });
      return linkResponse(link, now);
    });
    if (!result) throw new ApiError("CONFLICT");
    return result;
  }

  async status(session: SessionPrincipal, id: string) {
    return this.database.client.transaction(async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      const link = await tx.orm.public.PendingSignInLink.where({
        id,
        accountId: session.accountId,
      }).first();
      if (!link) throw new ApiError("NOT_FOUND");
      return linkResponse(link, now);
    });
  }

  async confirm(session: SessionPrincipal, id: string, input: ApprovalRequest) {
    const proof = await this.proofs.verify(session, input, "link_confirm", id);
    const accountId = session.accountId;
    const result = await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const link = await tx.orm.public.PendingSignInLink.where({ id, accountId }).first();
      if (!link) throw new ApiError("NOT_FOUND");
      if (link.status !== "pending" || link.expiresAt <= now || !link.issuer || !link.subject)
        return null;
      const { provider, issuer, subject } = link;
      const existing = await tx.orm.public.SignInIdentity.where((i) =>
        or(
          and(i.accountId.eq(accountId), i.provider.eq(provider)),
          and(i.issuer.eq(issuer), i.subject.eq(subject)),
        ),
      )
        .select("id")
        .first();
      if (existing) {
        {
          const required4 = await tx.orm.public.PendingSignInLink.where({ id }).updateFirst({
            status: "conflict",
            issuer: null,
            subject: null,
          });
          if (required4 === null) throw new Error("Record not found");
        }
        return null;
      }
      await tx.orm.public.SignInIdentity.create({
        accountId,
        provider,
        issuer,
        subject,
        original: false,
      });
      await invalidateCandidate(tx.orm, link.candidateKey, now, id);
      const confirmed = await tx.orm.public.PendingSignInLink.where({ id }).updateFirst({
        status: "confirmed",
        issuer: null,
        subject: null,
      });
      if (confirmed === null) throw new Error("Record not found");
      return linkResponse(confirmed, now);
    });
    if (!result) throw new ApiError("CONFLICT");
    return result;
  }

  async cancel(session: SessionPrincipal, id: string) {
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx.orm, session, now);
      const link = await tx.orm.public.PendingSignInLink.where({
        id,
        accountId: session.accountId,
      }).first();
      if (!link) throw new ApiError("NOT_FOUND");
      if (link.status === "canceled") return;
      if (link.status !== "pending" || link.expiresAt <= now) throw new ApiError("CONFLICT");
      {
        const required2 = await tx.orm.public.PendingSignInLink.where({ id }).updateFirst({
          status: "canceled",
          issuer: null,
          subject: null,
        });
        if (required2 === null) throw new Error("Record not found");
      }
    });
  }

  async unlink(session: SessionPrincipal, id: string, input: ApprovalRequest) {
    const proof = await this.proofs.verify(session, input, "unlink", id);
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const binding = await tx.orm.public.SignInIdentity.where({
        id,
        accountId: session.accountId,
        original: false,
      })
        .select("id")
        .first();
      if (!binding) throw new ApiError("NOT_FOUND");
      await tx.orm.public.AppSession.where({ identityId: id, revokedAt: null }).updateAndCount({
        revokedAt: now,
      });
      await tx.orm.public.DeletionSupportRequest.where({
        accountId: session.accountId,
        bindingId: id,
        status: "open",
      })
        .where((r) => r.expiresAt.gt(now))
        .updateAndCount({ status: "canceled", closedAt: now });
      {
        const required1 = await tx.orm.public.SignInIdentity.where({ id }).deleteFirst();
        if (required1 === null) throw new Error("Record not found");
      }
    });
  }
}
