import { Inject, Injectable } from "@nestjs/common";
import { and, type ModelAccessor } from "@prisma/orm-postgres/orm-client";
import type { db } from "../prisma/db.js";
type StaffPermission = typeof db.nativeEnums.public.StaffPermission.Value;
import type { Contract } from "../prisma/contract.d.js";
import type { PostgresClient } from "@prisma/orm-postgres/runtime";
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
const activeStaffSession = (now: Date) => (s: ModelAccessor<Contract, "StaffSession", "public">) =>
  and(
    s.expiresAt.gt(now),
    s.revokedAt.isNull(),
    s.staff.some((i) => i.disabledAt.isNull()),
  );

export type StaffPrincipal = { id: string; staffId: string };

export async function requireStaffSession(
  orm: PostgresClient<Contract>["orm"],
  staff: StaffPrincipal,
  now: Date,
) {
  const current = await orm.public.StaffSession.where({ ...staff, revokedAt: null })
    .where(activeStaffSession(now))
    .select("id")
    .first();
  if (!current) throw new ApiError("UNAUTHORIZED");
}

export async function requireStaffPermission(
  orm: PostgresClient<Contract>["orm"],
  staffId: string,
  permission: StaffPermission,
) {
  const grant = await orm.public.StaffPermissionGrant.where({ staffId, permission })
    .select("staffId")
    .first();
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
    const challenge = await this.database.orm.public.StaffChallenge.create({
      nonce: newCredential(),
      expiresAt: new Date(this.clock().getTime() + 120_000),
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
    const challenge = await this.database.orm.public.StaffChallenge.where({
      id: input.challengeId,
      consumedAt: null,
    })
      .where((c) => c.expiresAt.gt(now))
      .select("id", "nonce")
      .first();
    if (!challenge) throw new ApiError("UNAUTHORIZED");
    const handle = await this.verifyStaffProof(input.proof, key, challenge.nonce, now);
    return this.issue(handle, challenge.id);
  }

  async issue(handle: string, challengeId?: string) {
    const accessToken = `staff_${newCredential()}`;
    const accessHash = await credentialHash(accessToken);
    return retrySerializableTransaction(this.database, async (tx) => {
      const at = this.clock();
      const staff = await tx.orm.public.StaffIdentity.where((i) =>
        and(
          i.handle.eq(handle),
          i.disabledAt.isNull(),
          ...(challengeId ? [] : [i.staffPermissionGrants.some()]),
        ),
      )
        .select("id")
        .first();
      if (!staff) throw new ApiError("UNAUTHORIZED");
      if (challengeId) {
        const consumed = await tx.orm.public.StaffChallenge.where({
          id: challengeId,
          consumedAt: null,
        })
          .where((c) => c.expiresAt.gt(at))
          .updateAndCount({ consumedAt: at });
        if (consumed !== 1) throw new ApiError("UNAUTHORIZED");
      }
      const expiresAt = new Date(at.getTime() + 900_000);
      await tx.orm.public.StaffSession.create({ staffId: staff.id, accessHash, expiresAt });
      return { accessToken, expiresAt: expiresAt.toISOString() };
    });
  }

  async authenticate(credentials: string, permission?: StaffPermission): Promise<StaffPrincipal> {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET && !this.config.STAFF_GOOGLE_CLIENT_ID) {
      throw new ApiError("UNAVAILABLE");
    }
    const session = await this.database.orm.public.StaffSession.where(
      activeStaffSession(this.clock()),
    )
      .select("id", "staffId")
      .first({ accessHash: await credentialHash(credentials) });
    if (!session) throw new ApiError("UNAUTHORIZED");
    if (permission) await requireStaffPermission(this.database.orm, session.staffId, permission);
    return session;
  }

  async logout(staff: StaffPrincipal) {
    const now = this.clock();
    const result = await this.database.orm.public.StaffSession.where({ ...staff, revokedAt: null })
      .where(activeStaffSession(now))
      .updateAndCount({ revokedAt: now });
    if (result !== 1) throw new ApiError("UNAUTHORIZED");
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
