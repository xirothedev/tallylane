import { Inject, Injectable } from "@nestjs/common";
import {
  intentSchema,
  opaqueTokenSchema,
  protectedIntentSchema,
  type ChallengeRequest,
} from "@tallylane/contracts";
import { errors, jwtVerify } from "jose";
import { z } from "zod";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";

const claims = z.object({
  sub: z.string().min(1).max(255),
  intent: z.union([intentSchema, protectedIntentSchema]),
  nonce: opaqueTokenSchema,
});

@Injectable()
export class SyntheticProofVerifier {
  constructor(@Inject(API_CONFIGURATION) private readonly config: ApiConfiguration) {}

  requireEnabled() {
    if (this.config.SYNTHETIC_PROOF_SECRET === undefined) {
      throw new ApiError("UNAVAILABLE");
    }
    return new TextEncoder().encode(this.config.SYNTHETIC_PROOF_SECRET);
  }

  async verify(
    proof: string,
    challenge: { provider: ChallengeRequest["provider"]; intent: string; nonce: string },
    now: Date,
  ) {
    const key = this.requireEnabled();
    const issuer = `urn:tallylane:synthetic:${challenge.provider}`;
    try {
      const { payload } = await jwtVerify(proof, key, {
        algorithms: ["HS256"],
        issuer,
        audience: "tallylane-api:local",
        requiredClaims: ["iat", "exp"],
        maxTokenAge: "10m",
        currentDate: now,
      });
      const parsed = claims.safeParse(payload);
      if (
        parsed.success &&
        parsed.data.nonce === challenge.nonce &&
        parsed.data.intent === challenge.intent
      ) {
        return { issuer, subject: parsed.data.sub };
      }
    } catch (error) {
      if (!(error instanceof errors.JOSEError)) throw error;
    }
    throw new ApiError("UNAUTHORIZED");
  }
}
