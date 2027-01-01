import { Inject, Injectable } from "@nestjs/common";
import { and, type ModelAccessor } from "@prisma/orm-postgres/orm-client";
import type { db } from "../prisma/db.js";
type StaffPermission = typeof db.nativeEnums.public.StaffPermission.Value;
import type { Contract } from "../prisma/contract.d.js";
import type { PostgresClient, PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import { opaqueTokenSchema, type ExchangeRequest } from "@tallylane/contracts";
import { createRemoteJWKSet, errors, jwtVerify } from "jose";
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
const googleClaims = z.object({
  sub: z.string().min(1).max(255),
  nonce: opaqueTokenSchema,
  email: z.email(),
  email_verified: z.literal(true),
  hd: z.string().min(1).optional(),
  azp: z.string().optional(),
});
// An email in ADMIN_EMAILS grants every staff permission.
const adminPermissions: Record<StaffPermission, true> = {
  read_support_case: true,
  verify_support_case: true,
  read_diagnostics: true,
  assign_support_case: true,
  read_support_queue: true,
  read_operations: true,
  read_support_audit: true,
  read_operations_audit: true,
  read_rollout: true,
  change_rollout: true,
};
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

async function grantAdmin(orm: PostgresClient<Contract>["orm"], handle: string) {
  const staff =
    (await orm.public.StaffIdentity.where({ handle }).select("id").first()) ??
    (await orm.public.StaffIdentity.create({ handle }));
  const granted = await orm.public.StaffPermissionGrant.where({ staffId: staff.id })
    .select("permission")
    .all();
  const held = new Set(granted.map(({ permission }) => permission));
  const missing = (Object.keys(adminPermissions) as StaffPermission[]).filter(
    (permission) => !held.has(permission),
  );
  if (missing.length) {
    await orm.public.StaffPermissionGrant.createAll(
      missing.map((permission) => ({ staffId: staff.id, permission })),
    );
  }
}

@Injectable()
export class StaffSessions {
  private readonly googleKeys: ReturnType<typeof createRemoteJWKSet>;

  constructor(
    private readonly database: Database,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {
    this.googleKeys = createRemoteJWKSet(
      new URL(config.GOOGLE_TEST_JWKS_URL ?? "https://www.googleapis.com/oauth2/v3/certs"),
      { timeoutDuration: 2_000 },
    );
  }

  async challenge() {
    this.requireStaffSignIn();
    const challenge = await this.database.orm.public.StaffChallenge.create({
      nonce: newCredential(),
      expiresAt: new Date(this.clock().getTime() + 300_000),
    });
    return {
      challengeId: challenge.id,
      nonce: challenge.nonce,
      expiresAt: challenge.expiresAt.toISOString(),
    };
  }

  async exchange(input: ExchangeRequest) {
    this.requireStaffSignIn();
    const now = this.clock();
    const challenge = await this.database.orm.public.StaffChallenge.where({
      id: input.challengeId,
      consumedAt: null,
    })
      .where((c) => c.expiresAt.gt(now))
      .select("id", "nonce")
      .first();
    if (!challenge) throw new ApiError("UNAUTHORIZED");
    const secret = this.config.SYNTHETIC_STAFF_PROOF_SECRET;
    if (secret) {
      const key = new TextEncoder().encode(secret);
      const handle = await this.verifyStaffProof(input.proof, key, challenge.nonce, now);
      return this.issue(handle, challenge.id, false);
    }
    const subject = await this.verifyAdminProof(input.proof, challenge.nonce, now);
    return this.issue(`google:${await credentialHash(subject)}`, challenge.id, true);
  }

  private async issue(handle: string, challengeId: string, admin: boolean) {
    const accessToken = `staff_${newCredential()}`;
    const accessHash = await credentialHash(accessToken);
    const attempt = async (tx: PostgresTransactionContext<Contract>) => {
      const at = this.clock();
      if (admin) await grantAdmin(tx.orm, handle);
      const staff = await tx.orm.public.StaffIdentity.where({ handle, disabledAt: null })
        .select("id")
        .first();
      if (!staff) throw new ApiError("UNAUTHORIZED");
      const consumed = await tx.orm.public.StaffChallenge.where({
        id: challengeId,
        consumedAt: null,
      })
        .where((c) => c.expiresAt.gt(at))
        .updateAndCount({ consumedAt: at });
      if (consumed !== 1) throw new ApiError("UNAUTHORIZED");
      const expiresAt = new Date(at.getTime() + 900_000);
      await tx.orm.public.StaffSession.create({ staffId: staff.id, accessHash, expiresAt });
      return { accessToken, expiresAt: expiresAt.toISOString() };
    };
    // Two first sign-ins can race to create the identity; the retry reads the winning row.
    return retrySerializableTransaction(this.database, attempt, ["23505"]);
  }

  async authenticate(credentials: string, permission?: StaffPermission): Promise<StaffPrincipal> {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET && !this.config.ADMIN_EMAILS.length) {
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

  private requireStaffSignIn() {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET && !this.config.ADMIN_EMAILS.length) {
      throw new ApiError("UNAVAILABLE");
    }
  }

  private async verifyAdminProof(proof: string, nonce: string, now: Date) {
    const audience = this.config.GOOGLE_CLIENT_ID;
    if (!audience) throw new ApiError("UNAVAILABLE");
    try {
      const { payload } = await jwtVerify(proof, this.googleKeys, {
        algorithms: ["RS256"],
        issuer: ["https://accounts.google.com", "accounts.google.com"],
        audience,
        requiredClaims: ["iat", "exp", "sub", "nonce"],
        maxTokenAge: "5m",
        currentDate: now,
      });
      const result = googleClaims.safeParse(payload);
      if (result.success && payload.aud === audience && result.data.nonce === nonce) {
        const { sub, azp, hd } = result.data;
        const email = result.data.email.toLowerCase();
        // Google is authoritative only for its own and Workspace addresses.
        if (
          (azp === undefined || azp === audience) &&
          (hd !== undefined || email.endsWith("@gmail.com")) &&
          this.config.ADMIN_EMAILS.includes(email)
        ) {
          return sub;
        }
      }
    } catch (error) {
      if (error instanceof errors.JWKSTimeout || error instanceof TypeError) {
        throw new ApiError("UNAVAILABLE");
      }
      if (!(error instanceof errors.JOSEError)) throw error;
    }
    throw new ApiError("UNAUTHORIZED");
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
