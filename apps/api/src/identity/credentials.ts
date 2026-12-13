import { createHash, randomBytes } from "node:crypto";
import type { ApiConfiguration } from "../configuration.js";

export const newCredential = () => randomBytes(32).toString("base64url");
export const credentialHash = (token: string) =>
  createHash("sha256").update(token, "ascii").digest("hex");

export function issueCredentials(config: ApiConfiguration, now: Date, refreshExpiresAt?: Date) {
  const accessToken = newCredential();
  const refreshToken = newCredential();
  const refreshExpiry =
    refreshExpiresAt ?? new Date(now.getTime() + config.REFRESH_TTL_SECONDS * 1_000);
  const accessExpiry = new Date(
    Math.min(now.getTime() + config.ACCESS_TTL_SECONDS * 1_000, refreshExpiry.getTime()),
  );
  return {
    response: {
      accessToken,
      refreshToken,
      accessExpiresAt: accessExpiry.toISOString(),
      refreshExpiresAt: refreshExpiry.toISOString(),
    },
    stored: {
      accessHash: credentialHash(accessToken),
      refreshHash: credentialHash(refreshToken),
      accessExpiresAt: accessExpiry,
      refreshExpiresAt: refreshExpiry,
    },
  };
}
