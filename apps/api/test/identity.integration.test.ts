import { ok } from "node:assert/strict";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { SignJWT } from "jose";
import { challengeResponseSchema, profileSchema, sessionSchema } from "@tallylane/contracts";
import { createApi } from "../src/bootstrap.js";
import { verifyCompiledRuntime } from "./compiled-runtime.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const proofSecret = "synthetic-integration-secret-not-used-outside-tests";

describe.skipIf(!databaseUrl)("synthetic App account and session HTTP contract", () => {
  let app: Awaited<ReturnType<typeof createApi>>;
  let baseUrl: string;
  let seconds = 0;

  beforeAll(async () => {
    const start = Date.now();
    app = await createApi(
      {
        API_ENV: "test",
        DATABASE_URL: databaseUrl,
        SYNTHETIC_PROOF_SECRET: proofSecret,
        CHALLENGE_TTL_SECONDS: "5",
        ACCESS_TTL_SECONDS: "10",
        REFRESH_TTL_SECONDS: "60",
      },
      () => new Date(start + seconds * 1_000),
    );
    await app.listen(0, "127.0.0.1");
    baseUrl = await app.getUrl();
  });

  afterAll(async () => app?.close());

  function post(path: string, body: object) {
    return fetch(new URL(path, baseUrl), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
  }

  async function prepare(
    provider: "apple" | "google",
    intent: "register" | "sign_in",
    subject: string,
    expiration: string | number = "10m",
  ) {
    const response = await post("/v1/auth/challenges", { provider, intent });
    expect(response.status).toBe(201);
    expect(response.headers.get("cache-control")).toBe("no-store");
    const { challengeId, nonce } = challengeResponseSchema.parse(await response.json());
    const proof = await new SignJWT({ nonce, intent, email: "same@example.invalid" })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer(`urn:tallylane:synthetic:${provider}`)
      .setAudience("tallylane-api:local")
      .setSubject(subject)
      .setIssuedAt()
      .setExpirationTime(expiration)
      .sign(new TextEncoder().encode(proofSecret));
    return { challengeId, proof };
  }

  async function exchange(attempt: Awaited<ReturnType<typeof prepare>>) {
    const response = await post("/v1/auth/exchange", attempt);
    expect(response.status).toBe(200);
    return sessionSchema.parse(await response.json());
  }

  async function accountId(accessToken: string) {
    const response = await profile(accessToken);
    expect(response.status).toBe(200);
    return profileSchema.parse(await response.json()).accountId;
  }

  function profile(token: string, method = "GET") {
    return fetch(new URL(method === "GET" ? "/v1/me" : "/v1/sessions/current", baseUrl), {
      method,
      headers: { Authorization: `Bearer ${token}` },
    });
  }

  it("requires registration intent and exposes a minimal profile only to its active session", async () => {
    const subject = crypto.randomUUID();
    const signIn = await prepare("google", "sign_in", subject);
    const missing = await post("/v1/auth/exchange", signIn);
    expect(missing.status).toBe(409);
    expect(await missing.json()).toMatchObject({ code: "REGISTRATION_REQUIRED" });
    expect((await post("/v1/auth/exchange", signIn)).status).toBe(401);

    const registration = await prepare("google", "register", subject);
    const registered = await post("/v1/auth/exchange", registration);
    expect(registered.status).toBe(200);
    expect(registered.headers.get("cache-control")).toBe("no-store");
    const credentials = sessionSchema.parse(await registered.json());
    const self = await profile(credentials.accessToken);
    expect(self.status).toBe(200);
    expect(self.headers.get("cache-control")).toBe("no-store");
    expect(await self.json()).toEqual({
      accountId: expect.any(String),
      signInMethods: [{ provider: "google", original: true }],
    });
    const logout = await profile(credentials.accessToken, "DELETE");
    expect(logout.status).toBe(204);
    expect(logout.headers.get("cache-control")).toBe("no-store");
    expect(await logout.text()).toBe("");
    expect((await profile(credentials.accessToken)).status).toBe(401);
    expect(
      (await post("/v1/sessions/refresh", { refreshToken: credentials.refreshToken })).status,
    ).toBe(401);
  });

  it("converges parallel registration by verified subject and keeps same-email providers separate", async () => {
    const subject = crypto.randomUUID();
    const attempts = await Promise.all(
      Array.from({ length: 4 }, () => prepare("google", "register", subject)),
    );
    const sessions = await Promise.all(attempts.map(exchange));
    const accountIds = await Promise.all(sessions.map((session) => accountId(session.accessToken)));
    expect(new Set(accountIds).size).toBe(1);
    const apple = await exchange(await prepare("apple", "register", subject));
    expect(await accountId(apple.accessToken)).not.toBe(accountIds[0]);
    const different = await exchange(await prepare("google", "register", crypto.randomUUID()));
    expect(await accountId(different.accessToken)).not.toBe(accountIds[0]);
  });

  it("rejects a challenge bound to a different proof and allows only one concurrent exchange", async () => {
    const subject = crypto.randomUUID();
    const original = await prepare("apple", "register", subject);
    const other = await prepare("apple", "register", subject);
    const wrongNonce = await post("/v1/auth/exchange", {
      challengeId: original.challengeId,
      proof: other.proof,
    });
    expect(wrongNonce.status).toBe(401);
    const responses = await Promise.all([
      post("/v1/auth/exchange", original),
      post("/v1/auth/exchange", original),
    ]);
    expect(responses.map((response) => response.status).sort()).toEqual([200, 401]);
  });

  it("rotates refresh credentials once and requires sign-in if the successful response is lost", async () => {
    const subject = crypto.randomUUID();
    const initial = await exchange(await prepare("google", "register", subject));
    const oldAccount = await accountId(initial.accessToken);
    const payload = { refreshToken: initial.refreshToken };
    const responses = await Promise.all([
      post("/v1/sessions/refresh", payload),
      post("/v1/sessions/refresh", payload),
    ]);
    expect(responses.map((response) => response.status).sort()).toEqual([200, 401]);
    await responses.find((response) => response.ok)?.body?.cancel();
    expect((await post("/v1/sessions/refresh", payload)).status).toBe(401);
    expect((await profile(initial.accessToken)).status).toBe(401);
    const renewed = await exchange(await prepare("google", "sign_in", subject));
    expect(await accountId(renewed.accessToken)).toBe(oldAccount);
  });

  it("rejects expired challenges and credentials at their expiration boundary", async () => {
    const subject = crypto.randomUUID();
    const stale = await prepare("google", "register", subject);
    seconds += 5;
    expect((await post("/v1/auth/exchange", stale)).status).toBe(401);
    const fresh = await exchange(await prepare("google", "register", subject));
    seconds += 10;
    expect((await profile(fresh.accessToken)).status).toBe(401);
    const rotation = await post("/v1/sessions/refresh", { refreshToken: fresh.refreshToken });
    expect(rotation.status).toBe(200);
    expect(rotation.headers.get("cache-control")).toBe("no-store");
    const rotated = sessionSchema.parse(await rotation.json());
    expect(rotated.refreshExpiresAt).toBe(fresh.refreshExpiresAt);
    seconds += 50;
    expect(
      (await post("/v1/sessions/refresh", { refreshToken: rotated.refreshToken })).status,
    ).toBe(401);
  });

  it("advertises readiness with the disposable database online", async () => {
    const response = await fetch(new URL("/ready", baseUrl));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "ready" });
  });

  it("rejects an expired signed proof even when its challenge is valid", async () => {
    const expired = await prepare("apple", "register", crypto.randomUUID(), "1s ago");
    expect((await post("/v1/auth/exchange", expired)).status).toBe(401);
  });

  it("drains the compiled service with typed HTTP errors and allowlisted logs", async () => {
    ok(databaseUrl);
    await verifyCompiledRuntime(databaseUrl, proofSecret);
  }, 7_000);
});
