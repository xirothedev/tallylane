import { Inject, Injectable } from "@nestjs/common";
import type { PendingSignInLink } from "../generated/prisma/client.js";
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
      const existing = await tx.signInIdentity.findFirst({
        where: { OR: [{ accountId, provider }, proof.identity] },
        select: { id: true },
      });
      if (existing || (await identityIsBlocked(tx, key, proof.challenge.createdAt))) return null;
      await tx.pendingSignInLink.updateMany({
        where: { accountId, provider, status: "pending", expiresAt: { lte: now } },
        data: { status: "expired", issuer: null, subject: null },
      });
      const pending = await tx.pendingSignInLink.findFirst({
        where: { accountId, provider, status: "pending" },
        select: { id: true },
      });
      if (pending) return null;
      const link = await tx.pendingSignInLink.create({
        data: {
          accountId,
          provider,
          candidateKey: key,
          ...proof.identity,
          expiresAt: new Date(now.getTime() + 900_000),
        },
      });
      return linkResponse(link, now);
    });
    if (!result) throw new ApiError("CONFLICT");
    return result;
  }

  async status(session: SessionPrincipal, id: string) {
    return this.database.$transaction(async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx, session, now);
      const link = await tx.pendingSignInLink.findFirst({
        where: { id, accountId: session.accountId },
      });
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
      const link = await tx.pendingSignInLink.findFirst({ where: { id, accountId } });
      if (!link) throw new ApiError("NOT_FOUND");
      if (link.status !== "pending" || link.expiresAt <= now || !link.issuer || !link.subject)
        return null;
      const { provider, issuer, subject } = link;
      const existing = await tx.signInIdentity.findFirst({
        where: {
          OR: [
            { accountId, provider },
            { issuer, subject },
          ],
        },
        select: { id: true },
      });
      if (existing) {
        await tx.pendingSignInLink.update({
          where: { id },
          data: { status: "conflict", issuer: null, subject: null },
        });
        return null;
      }
      await tx.signInIdentity.create({
        data: { accountId, provider, issuer, subject, original: false },
      });
      await invalidateCandidate(tx, link.candidateKey, now, id);
      const confirmed = await tx.pendingSignInLink.update({
        where: { id },
        data: { status: "confirmed", issuer: null, subject: null },
      });
      return linkResponse(confirmed, now);
    });
    if (!result) throw new ApiError("CONFLICT");
    return result;
  }

  async cancel(session: SessionPrincipal, id: string) {
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireCurrentSession(tx, session, now);
      const link = await tx.pendingSignInLink.findFirst({
        where: { id, accountId: session.accountId },
      });
      if (!link) throw new ApiError("NOT_FOUND");
      if (link.status === "canceled") return;
      if (link.status !== "pending" || link.expiresAt <= now) throw new ApiError("CONFLICT");
      await tx.pendingSignInLink.update({
        where: { id },
        data: { status: "canceled", issuer: null, subject: null },
      });
    });
  }

  async unlink(session: SessionPrincipal, id: string, input: ApprovalRequest) {
    const proof = await this.proofs.verify(session, input, "unlink", id);
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.proofs.consume(tx, session, proof, now);
      const binding = await tx.signInIdentity.findFirst({
        where: { id, accountId: session.accountId, original: false },
        select: { id: true },
      });
      if (!binding) throw new ApiError("NOT_FOUND");
      await tx.appSession.updateMany({
        where: { identityId: id, revokedAt: null },
        data: { revokedAt: now },
      });
      await tx.deletionSupportRequest.updateMany({
        where: {
          accountId: session.accountId,
          bindingId: id,
          status: "open",
          expiresAt: { gt: now },
        },
        data: { status: "canceled", closedAt: now },
      });
      await tx.signInIdentity.delete({ where: { id } });
    });
  }
}
