import { Inject, Injectable } from "@nestjs/common";
import type { Prisma, StaffPermission } from "../generated/prisma/client.js";
import { opaqueTokenSchema, type ExchangeRequest } from "@tallylane/contracts";
import { errors, jwtVerify } from "jose";
import { z } from "zod";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash, newCredential } from "../identity/credentials.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";

const claims = z.object({ sub: z.string().min(1).max(128), nonce: opaqueTokenSchema });
const activeStaffSession = (now: Date) => ({
  expiresAt: { gt: now },
  revokedAt: null,
  staff: { disabledAt: null },
});

export type StaffPrincipal = { id: string; staffId: string };

export async function requireStaffSession(
  tx: Prisma.TransactionClient,
  staff: StaffPrincipal,
  now: Date,
) {
  const current = await tx.staffSession.findFirst({
    where: { ...staff, ...activeStaffSession(now) },
    select: { id: true },
  });
  if (!current) throw new ApiError("UNAUTHORIZED");
}

export async function requireStaffPermission(
  tx: Prisma.TransactionClient,
  staffId: string,
  permission: StaffPermission,
) {
  const grant = await tx.staffPermissionGrant.findUnique({
    where: { staffId_permission: { staffId, permission } },
    select: { staffId: true },
  });
  if (!grant) throw new ApiError("FORBIDDEN");
}

@Injectable()
export class StaffSessions {
  constructor(
    private readonly database: Database,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async challenge() {
    this.requireProofKey();
    const challenge = await this.database.staffChallenge.create({
      data: { nonce: newCredential(), expiresAt: new Date(this.clock().getTime() + 120_000) },
    });
    return {
      challengeId: challenge.id,
      nonce: challenge.nonce,
      expiresAt: challenge.expiresAt.toISOString(),
    };
  }

  async exchange(input: ExchangeRequest) {
    const key = this.requireProofKey();
    const now = this.clock();
    const challenge = await this.database.staffChallenge.findFirst({
      where: { id: input.challengeId, expiresAt: { gt: now }, consumedAt: null },
      select: { id: true, nonce: true },
    });
    if (!challenge) throw new ApiError("UNAUTHORIZED");
    const handle = await this.verifyStaffProof(input.proof, key, challenge.nonce, now);
    return this.issue(handle, challenge.id);
  }

  async issue(handle: string, challengeId?: string) {
    const accessToken = `staff_${newCredential()}`;
    const accessHash = await credentialHash(accessToken);
    return retrySerializableTransaction(this.database, async (tx) => {
      const at = this.clock();
      const staff = await tx.staffIdentity.findUnique({
        where: { handle, disabledAt: null, ...(!challengeId && { permissions: { some: {} } }) },
        select: { id: true },
      });
      if (!staff) throw new ApiError("UNAUTHORIZED");
      if (challengeId) {
        const consumed = await tx.staffChallenge.updateMany({
          where: { id: challengeId, consumedAt: null, expiresAt: { gt: at } },
          data: { consumedAt: at },
        });
        if (consumed.count !== 1) throw new ApiError("UNAUTHORIZED");
      }
      const expiresAt = new Date(at.getTime() + 900_000);
      await tx.staffSession.create({ data: { staffId: staff.id, accessHash, expiresAt } });
      return { accessToken, expiresAt: expiresAt.toISOString() };
    });
  }

  async authenticate(credentials: string, permission?: StaffPermission): Promise<StaffPrincipal> {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET && !this.config.STAFF_GOOGLE_CLIENT_ID) {
      throw new ApiError("UNAVAILABLE");
    }
    const session = await this.database.staffSession.findUnique({
      where: { accessHash: await credentialHash(credentials), ...activeStaffSession(this.clock()) },
      select: { id: true, staffId: true },
    });
    if (!session) throw new ApiError("UNAUTHORIZED");
    if (permission) await requireStaffPermission(this.database, session.staffId, permission);
    return session;
  }

  async logout(staff: StaffPrincipal) {
    const now = this.clock();
    const result = await this.database.staffSession.updateMany({
      where: { ...staff, ...activeStaffSession(now) },
      data: { revokedAt: now },
    });
    if (result.count !== 1) throw new ApiError("UNAUTHORIZED");
  }

  private requireProofKey() {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
    return new TextEncoder().encode(this.config.SYNTHETIC_STAFF_PROOF_SECRET);
  }

  private async verifyStaffProof(proof: string, key: Uint8Array, nonce: string, now: Date) {
    try {
      const { payload } = await jwtVerify(proof, key, {
        algorithms: ["HS256"],
        issuer: "urn:tallylane:synthetic:staff",
        audience: "tallylane-admin:local",
        requiredClaims: ["iat", "exp"],
        maxTokenAge: "2m",
        currentDate: now,
      });
      const result = claims.safeParse(payload);
      if (result.success && result.data.nonce === nonce) return result.data.sub;
    } catch (error) {
      if (!(error instanceof errors.JOSEError)) throw error;
    }
    throw new ApiError("UNAUTHORIZED");
  }
}
