import { Inject, Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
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
import { ProviderProofVerifier } from "./provider-proof.js";
import { signInIdentitySelect } from "./sign-in-identity.select.js";

export type SessionPrincipal = { id: string; accountId: string };

@Injectable()
export class IdentityService {
  constructor(
    private readonly database: Database,
    private readonly verifier: ProviderProofVerifier,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async challenge(input: ChallengeRequest): Promise<ChallengeResponse> {
    await this.verifier.requireEnabled(input.provider);
    const createdAt = this.clock();
    const expiresAt = new Date(createdAt.getTime() + this.config.CHALLENGE_TTL_SECONDS * 1_000);
    const challenge = await this.database.orm.public.AuthChallenge.create({
      ...input,
      nonce: newCredential(),
      createdAt,
      expiresAt,
    });
    return {
      challengeId: challenge.id,
      nonce: challenge.nonce,
      expiresAt: expiresAt.toISOString(),
    };
  }

  async exchange(input: ExchangeRequest): Promise<AppSessionResponse> {
    const challenge = await this.database.orm.public.AuthChallenge.where({
      id: input.challengeId,
    }).first();
    const verificationTime = this.clock();
    if (!challenge || challenge.consumedAt || challenge.expiresAt <= verificationTime) {
      throw new ApiError("UNAUTHORIZED");
    }
    const identity = await this.verifier.verify(input.proof, challenge, verificationTime);
    const key = await candidateKey(identity);
    const result = await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      const consumed = await tx.orm.public.AuthChallenge.where({ id: challenge.id })
        .where((c) => and(c.consumedAt.isNull(), c.expiresAt.gt(now)))
        .updateAndCount({ consumedAt: now });
      if (consumed !== 1 || (await identityIsBlocked(tx.orm, key, challenge.createdAt))) {
        throw new ApiError("UNAUTHORIZED");
      }
      const existing = await tx.orm.public.SignInIdentity.select(
        ...signInIdentitySelect.accountBinding,
      )
        .include("account", (a) => a.select("deletionConfirmedAt"))
        .where((i) => and(i.issuer.eq(identity.issuer), i.subject.eq(identity.subject)))
        .first();
      if (existing?.account?.deletionConfirmedAt) throw new ApiError("UNAUTHORIZED");
      let binding: { id: string; accountId: string };
      if (!existing) {
        if (challenge.intent !== "register") return undefined;
        const account = await tx.orm.public.AppAccount.create({});
        const created = await tx.orm.public.SignInIdentity.select(
          ...signInIdentitySelect.accountBinding,
        ).create({
          accountId: account.id,
          provider: challenge.provider,
          ...identity,
          original: true,
        });
        binding = created;
        await invalidateCandidate(tx.orm, key, now);
      } else {
        binding = existing;
      }
      const session = await issueCredentials(this.config, now);
      await tx.orm.public.AppSession.create({
        accountId: binding.accountId,
        identityId: binding.id,
        ...session.stored,
      });
      return session.response;
    });
    if (!result) throw new ApiError("REGISTRATION_REQUIRED");
    return result;
  }

  async refresh(token: string): Promise<AppSessionResponse> {
    const now = this.clock();
    const refreshHash = await credentialHash(token);
    const current = await this.database.orm.public.AppSession.select(...appSessionSelect.refresh)
      .where((s) =>
        and(
          s.revokedAt.isNull(),
          s.identityId.isNotNull(),
          s.account.some((a) => a.deletionConfirmedAt.isNull()),
          s.refreshExpiresAt.gt(now),
        ),
      )
      .first({ refreshHash });
    if (!current) throw new ApiError("UNAUTHORIZED");
    const credentials = await issueCredentials(this.config, now, current.refreshExpiresAt);
    const updated = await this.database.orm.public.AppSession.where({
      id: current.id,
      // A concurrent refresh that already rotated this token must win.
      refreshHash,
      revokedAt: null,
    })
      .where((s) => s.refreshExpiresAt.gt(this.clock()))
      .updateAndCount(credentials.stored);
    if (updated !== 1) throw new ApiError("UNAUTHORIZED");
    return credentials.response;
  }

  async authenticate(token: string): Promise<SessionPrincipal> {
    const session = await this.database.orm.public.AppSession.select(...appSessionSelect.principal)
      .where((s) =>
        and(
          s.accessExpiresAt.gt(this.clock()),
          s.revokedAt.isNull(),
          s.identityId.isNotNull(),
          s.account.some((a) => a.deletionConfirmedAt.isNull()),
        ),
      )
      .first({ accessHash: await credentialHash(token) });
    if (!session) throw new ApiError("UNAUTHORIZED");
    return session;
  }

  async logout(session: SessionPrincipal) {
    await this.database.orm.public.AppSession.where({
      id: session.id,
      accountId: session.accountId,
      revokedAt: null,
    }).updateAndCount({ revokedAt: this.clock() });
  }

  async profile(session: SessionPrincipal): Promise<AppAccountProfile> {
    const account = await this.database.orm.public.AppAccount.select(...appAccountSelect.self)
      .include("signInIdentities", (i) =>
        i.select(...signInIdentitySelect.summary).orderBy((i) => i.provider.asc()),
      )
      .where((a) => and(a.id.eq(session.accountId), a.deletionConfirmedAt.isNull()))
      .first();
    if (!account) throw new ApiError("UNAUTHORIZED");
    return { accountId: account.id, signInMethods: account.signInIdentities };
  }
}
