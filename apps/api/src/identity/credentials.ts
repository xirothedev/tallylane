import type { ApiConfiguration } from "../configuration.js";

export const newCredential = () =>
  Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString("base64url");

export async function credentialHash(token: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(token));
  return Buffer.from(digest).toString("hex");
}

export async function issueCredentials(
  config: ApiConfiguration,
  now: Date,
  refreshExpiresAt?: Date,
) {
  const accessToken = newCredential();
  const refreshToken = newCredential();
  const refreshExpiry =
    refreshExpiresAt ?? new Date(now.getTime() + config.REFRESH_TTL_SECONDS * 1_000);
  const accessExpiry = new Date(
    Math.min(now.getTime() + config.ACCESS_TTL_SECONDS * 1_000, refreshExpiry.getTime()),
  );
  const [accessHash, refreshHash] = await Promise.all([
    credentialHash(accessToken),
    credentialHash(refreshToken),
  ]);
  return {
    response: {
      accessToken,
      refreshToken,
      accessExpiresAt: accessExpiry.toISOString(),
      refreshExpiresAt: refreshExpiry.toISOString(),
    },
    stored: {
      accessHash,
      refreshHash,
      accessExpiresAt: accessExpiry,
      refreshExpiresAt: refreshExpiry,
    },
  };
}
