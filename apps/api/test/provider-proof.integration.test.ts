import { afterAll, beforeAll, expect, it } from "vitest";
import { createServer } from "node:http";
import { exportJWK, generateKeyPair, SignJWT } from "jose";
import { challengeResponseSchema } from "@tallylane/contracts";
import { createApi } from "../src/bootstrap.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const audience = "tallylane-test.apps.googleusercontent.com";
const issuer = "https://accounts.google.com";
const signingKeys = await generateKeyPair("RS256");
const publicKey = await exportJWK(signingKeys.publicKey);
const keys = createServer((_request, response) => {
  response.setHeader("Content-Type", "application/json");
  response.end(JSON.stringify({ keys: [{ ...publicKey, kid: "fixture", alg: "RS256" }] }));
});
let api: Awaited<ReturnType<typeof createApi>> | undefined;
let base: string;

beforeAll(async () => {
  if (!databaseUrl) return;
  await new Promise<void>((resolve) => keys.listen(0, "127.0.0.1", resolve));
  const address = keys.address();
  if (!address || typeof address === "string") throw new Error("Expected TCP listener");
  api = await createApi({
    API_ENV: "test",
    DATABASE_URL: databaseUrl,
    GOOGLE_CLIENT_ID: audience,
    GOOGLE_TEST_JWKS_URL: `http://127.0.0.1:${address.port}/keys`,
  });
  await api.listen(0, "127.0.0.1");
  base = await api.getUrl();
});

afterAll(async () => {
  await api?.close();
  keys.close();
});

function post(path: string, body: object) {
  return fetch(new URL(path, base), {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

it.skipIf(!databaseUrl)(
  "accepts a provider-signed Google proof only for its issued challenge",
  async () => {
    const response = await post("/v1/auth/challenges", { provider: "google", intent: "register" });
    expect(response.status).toBe(201);
    const { challengeId, nonce } = challengeResponseSchema.parse(await response.json());
    const subject = crypto.randomUUID();
    const proofFor = (claimedNonce: string, claimedAudience: string) =>
      new SignJWT({ nonce: claimedNonce })
        .setProtectedHeader({ alg: "RS256", kid: "fixture" })
        .setIssuer(issuer)
        .setAudience(claimedAudience)
        .setSubject(subject)
        .setIssuedAt()
        .setExpirationTime("2m")
        .sign(signingKeys.privateKey);

    for (const proof of [
      await proofFor("another-nonce", audience),
      await proofFor(nonce, "staff"),
    ]) {
      const rejected = await post("/v1/auth/exchange", { challengeId, proof });
      expect(rejected.status).toBe(401);
      await rejected.body?.cancel();
    }
    const proof = await proofFor(nonce, audience);
    const accepted = await post("/v1/auth/exchange", { challengeId, proof });
    expect(accepted.status).toBe(200);
    await accepted.body?.cancel();
    const replay = await post("/v1/auth/exchange", { challengeId, proof });
    expect(replay.status).toBe(401);
  },
);

it.skipIf(!databaseUrl)(
  "binds staff Google OAuth to the originating browser and its separate client",
  async () => {
    const clientId = "tallylane-staff-test.apps.googleusercontent.com";
    const callback = "http://localhost:3000/v1/admin/auth/google/callback";
    const staffApi = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl,
      GOOGLE_CLIENT_ID: audience,
      STAFF_GOOGLE_CLIENT_ID: clientId,
      STAFF_GOOGLE_CLIENT_SECRET: "fixture-not-a-live-secret",
      STAFF_GOOGLE_CALLBACK_URL: callback,
    });
    try {
      await staffApi.listen(0, "127.0.0.1");
      const origin = await staffApi.getUrl();
      const start = await fetch(new URL("/v1/admin/auth/google", origin), { redirect: "manual" });
      expect(start.status).toBe(302);
      const redirect = new URL(start.headers.get("location")!);
      expect(redirect.origin).toBe("https://accounts.google.com");
      expect(redirect.searchParams.get("client_id")).toBe(clientId);
      expect(redirect.searchParams.get("redirect_uri")).toBe(callback);
      expect(redirect.searchParams.get("code_challenge_method")).toBe("S256");
      expect(redirect.searchParams.get("code_challenge")).toMatch(/^[A-Za-z0-9_-]{43}$/);
      expect(start.headers.get("cache-control")).toBe("no-store");
      expect(start.headers.get("set-cookie")).toContain("HttpOnly; SameSite=Lax");
      const forged = new URL("/v1/admin/auth/google/callback", origin);
      forged.searchParams.set("code", "untrusted-code");
      forged.searchParams.set("state", redirect.searchParams.get("state")!);
      const rejected = await fetch(forged);
      expect(rejected.status).toBe(401);
      expect(await rejected.text()).not.toContain("untrusted-code");
      await start.body?.cancel();
    } finally {
      await staffApi.close();
    }
  },
);
