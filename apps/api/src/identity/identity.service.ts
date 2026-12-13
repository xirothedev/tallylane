import { Inject, Injectable } from "@nestjs/common";
import type {
  AppAccountProfile,
  AppSessionResponse,
  ChallengeRequest,
  ChallengeResponse,
  ExchangeRequest,
} from "@tallylane/contracts";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import {
  candidateKey,
  retrySerializableTransaction,
  invalidateCandidate,
  identityIsBlocked,
} from "./identity-transaction.js";
import { appAccountSelect } from "./app-account.select.js";
import { appSessionSelect } from "./app-session.select.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash, issueCredentials, newCredential } from "./credentials.js";
import { SyntheticProofVerifier } from "./synthetic-proof.js";
import { signInIdentitySelect } from "./sign-in-identity.select.js";

export type SessionPrincipal = { id: string; accountId: string };

@Injectable()
export class IdentityService {
  constructor(
    private readonly database: Database,
    private readonly verifier: SyntheticProofVerifier,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async challenge(input: ChallengeRequest): Promise<ChallengeResponse> {
    this.verifier.requireEnabled();
    const createdAt = this.clock();
    const expiresAt = new Date(createdAt.getTime() + this.config.CHALLENGE_TTL_SECONDS * 1_000);
    const challenge = await this.database.authChallenge.create({
      data: { ...input, nonce: newCredential(), createdAt, expiresAt },
    });
    return {
      challengeId: challenge.id,
      nonce: challenge.nonce,
      expiresAt: expiresAt.toISOString(),
    };
  }

  async exchange(input: ExchangeRequest): Promise<AppSessionResponse> {
    this.verifier.requireEnabled();
    const challenge = await this.database.authChallenge.findUnique({
      where: { id: input.challengeId },
    });
    const verificationTime = this.clock();
    if (!challenge || challenge.consumedAt || challenge.expiresAt <= verificationTime) {
      throw new ApiError("UNAUTHORIZED");
    }
    const identity = await this.verifier.verify(input.proof, challenge, verificationTime);
    const issuer_subject = { issuer: identity.issuer, subject: identity.subject };
    const key = await candidateKey(identity);
    const result = await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      const consumed = await tx.authChallenge.updateMany({
        where: { id: challenge.id, consumedAt: null, expiresAt: { gt: now } },
        data: { consumedAt: now },
      });
      if (consumed.count !== 1 || (await identityIsBlocked(tx, key, challenge.createdAt))) {
        throw new ApiError("UNAUTHORIZED");
      }
      const existing = await tx.signInIdentity.findUnique({
        where: { issuer_subject },
        select: {
          ...signInIdentitySelect.accountBinding,
          account: { select: { deletionConfirmedAt: true } },
        },
      });
      if (existing?.account.deletionConfirmedAt) throw new ApiError("UNAUTHORIZED");
      let binding = existing;
      if (!binding) {
        if (challenge.intent !== "register") return undefined;
        const account = await tx.appAccount.create({
          data: {
            identities: { create: { ...identity, provider: challenge.provider, original: true } },
          },
          select: { identities: { select: signInIdentitySelect.accountBinding } },
        });
        binding = { ...account.identities[0], account: { deletionConfirmedAt: null } };
        await invalidateCandidate(tx, key, now);
      }
      const session = await issueCredentials(this.config, now);
      await tx.appSession.create({
        data: { accountId: binding.accountId, identityId: binding.id, ...session.stored },
      });
      return session.response;
    });
    if (!result) throw new ApiError("REGISTRATION_REQUIRED");
    return result;
  }

  async refresh(token: string): Promise<AppSessionResponse> {
    this.verifier.requireEnabled();
    const now = this.clock();
    const where = {
      refreshHash: await credentialHash(token),
      revokedAt: null,
      identityId: { not: null },
      account: { deletionConfirmedAt: null },
      refreshExpiresAt: { gt: now },
    };
    const current = await this.database.appSession.findFirst({
      where,
      select: appSessionSelect.refresh,
    });
    if (!current) throw new ApiError("UNAUTHORIZED");
    const credentials = await issueCredentials(this.config, now, current.refreshExpiresAt);
    const updated = await this.database.appSession.updateMany({
      where: { ...where, id: current.id, refreshExpiresAt: { gt: this.clock() } },
      data: credentials.stored,
    });
    if (updated.count !== 1) throw new ApiError("UNAUTHORIZED");
    return credentials.response;
  }

  async authenticate(token: string): Promise<SessionPrincipal> {
    this.verifier.requireEnabled();
    const session = await this.database.appSession.findFirst({
      where: {
        accessHash: await credentialHash(token),
        accessExpiresAt: { gt: this.clock() },
        revokedAt: null,
        identityId: { not: null },
        account: { deletionConfirmedAt: null },
      },
      select: appSessionSelect.principal,
    });
    if (!session) throw new ApiError("UNAUTHORIZED");
    return session;
  }

  async logout(session: SessionPrincipal) {
    await this.database.appSession.updateMany({
      where: { id: session.id, accountId: session.accountId, revokedAt: null },
      data: { revokedAt: this.clock() },
    });
  }

  async profile(session: SessionPrincipal): Promise<AppAccountProfile> {
    const account = await this.database.appAccount.findUnique({
      where: { id: session.accountId, deletionConfirmedAt: null },
      select: appAccountSelect.self,
    });
    if (!account) throw new ApiError("UNAUTHORIZED");
    return { accountId: account.id, signInMethods: account.identities };
  }
}
