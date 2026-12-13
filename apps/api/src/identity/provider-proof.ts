import { Inject, Injectable } from "@nestjs/common";
import type { ChallengeRequest } from "@tallylane/contracts";
import { createRemoteJWKSet, errors, jwtVerify } from "jose";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import { Operations } from "../operations/operations.js";
import { SyntheticProofVerifier } from "./synthetic-proof.js";

const googleIssuer = "https://accounts.google.com";
type ProofChallenge = { provider: ChallengeRequest["provider"]; nonce: string; intent: string };

@Injectable()
export class ProviderProofVerifier {
  private readonly appleKeys?: ReturnType<typeof createRemoteJWKSet>;
  private readonly googleKeys: ReturnType<typeof createRemoteJWKSet>;

  constructor(
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    private readonly synthetic: SyntheticProofVerifier,
    private readonly operations: Operations,
  ) {
    this.googleKeys = createRemoteJWKSet(
      new URL(config.GOOGLE_TEST_JWKS_URL ?? "https://www.googleapis.com/oauth2/v3/certs"),
      { timeoutDuration: 2_000 },
    );
    if (config.APPLE_EMULATOR_JWKS_URL) {
      this.appleKeys = createRemoteJWKSet(new URL(config.APPLE_EMULATOR_JWKS_URL), {
        timeoutDuration: 2_000,
      });
    }
  }

  async requireEnabled(provider: ProofChallenge["provider"]) {
    if (this.config.SYNTHETIC_PROOF_SECRET) return;
    if (provider === "google" ? !this.config.GOOGLE_CLIENT_ID : !this.appleKeys) {
      throw new ApiError("UNAVAILABLE");
    }
    if (provider === "google") await this.operations.requireEnabled("google_sign_in");
  }

  async verify(proof: string, challenge: ProofChallenge, now: Date) {
    await this.requireEnabled(challenge.provider);
    if (this.config.SYNTHETIC_PROOF_SECRET) return this.synthetic.verify(proof, challenge, now);
    const google = challenge.provider === "google";
    const audience = google ? this.config.GOOGLE_CLIENT_ID : this.config.APPLE_EMULATOR_CLIENT_ID;
    const issuer = google ? googleIssuer : this.config.APPLE_EMULATOR_ISSUER;
    const keys = google ? this.googleKeys : this.appleKeys;
    if (!keys || !issuer || !audience) throw new ApiError("UNAVAILABLE");
    try {
      const { payload } = await jwtVerify(proof, keys, {
        algorithms: ["RS256"],
        issuer: google ? [issuer, "accounts.google.com"] : issuer,
        audience,
        requiredClaims: ["iat", "exp", "sub", "nonce"],
        maxTokenAge: "2m",
        currentDate: now,
      });
      if (
        payload.aud === audience &&
        (payload.azp === undefined ||
          payload.azp === audience ||
          (google && payload.azp === this.config.GOOGLE_IOS_CLIENT_ID)) &&
        payload.sub &&
        payload.sub.length <= 255 &&
        payload.nonce === challenge.nonce
      ) {
        return { issuer: google ? issuer : "urn:tallylane:emulator:apple", subject: payload.sub };
      }
    } catch (error) {
      if (error instanceof errors.JWKSTimeout || error instanceof TypeError) {
        throw new ApiError("UNAVAILABLE");
      }
      if (!(error instanceof errors.JOSEError)) throw error;
    }
    throw new ApiError("UNAUTHORIZED");
  }
}
