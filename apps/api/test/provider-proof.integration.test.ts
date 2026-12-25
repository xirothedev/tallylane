import { afterAll, beforeAll, expect, it } from "vitest";
import { createHash } from "node:crypto";
import { Database } from "../src/database.js";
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
    const subject = crypto.randomUUID();
    let nonce = "";
    let codeChallenge = "";
    let exchanges = 0;
    const mock = createServer(async (request, response) => {
      response.setHeader("Content-Type", "application/json");
      if (request.url === "/keys") {
        response.end(JSON.stringify({ keys: [{ ...publicKey, kid: "fixture", alg: "RS256" }] }));
        return;
      }
      let raw = "";
      for await (const chunk of request) raw += chunk;
      const form = new URLSearchParams(raw);
      if (
        request.url !== "/token" ||
        form.get("code") !== "fixture-code" ||
        form.get("client_id") !== clientId ||
        form.get("redirect_uri") !== callback ||
        createHash("sha256")
          .update(form.get("code_verifier") ?? "")
          .digest("base64url") !== codeChallenge
      ) {
        response.statusCode = 400;
        response.end(JSON.stringify({ error: "invalid_grant" }));
        return;
      }
      exchanges++;
      const idToken = await new SignJWT({ nonce })
        .setProtectedHeader({ alg: "RS256", kid: "fixture" })
        .setIssuer(issuer)
        .setAudience(clientId)
        .setSubject(subject)
        .setIssuedAt()
        .setExpirationTime("2m")
        .sign(signingKeys.privateKey);
      response.end(JSON.stringify({ access_token: "fixture-access", id_token: idToken }));
    });
    await new Promise<void>((resolve) => mock.listen(0, "127.0.0.1", resolve));
    const address = mock.address();
    if (!address || typeof address === "string") throw new Error("Expected TCP listener");
    const staffApi = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl,
      GOOGLE_CLIENT_ID: audience,
      STAFF_GOOGLE_CLIENT_ID: clientId,
      STAFF_GOOGLE_CLIENT_SECRET: "fixture-not-a-live-secret",
      STAFF_GOOGLE_CALLBACK_URL: callback,
      STAFF_GOOGLE_TEST_ORIGIN: `http://127.0.0.1:${address.port}`,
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
      nonce = redirect.searchParams.get("nonce")!;
      codeChallenge = redirect.searchParams.get("code_challenge")!;
      const staff = await staffApi.get(Database).orm.public.StaffIdentity.create({
        handle: `google:${createHash("sha256").update(subject).digest("hex")}`,
      });
      await staffApi.get(Database).orm.public.StaffPermissionGrant.create({
        staffId: staff.id,
        permission: "read_support_case",
      });
      const cookie = start.headers.get("set-cookie")!.split(";")[0];
      forged.searchParams.set("code", "fixture-code");
      const callbackResponse = await fetch(forged, { headers: { cookie } });
      expect(callbackResponse.status).toBe(200);
      const { accessToken } = (await callbackResponse.json()) as { accessToken: string };
      expect(exchanges).toBe(1);
      expect((await fetch(forged, { headers: { cookie } })).status).toBe(401);
      expect(exchanges).toBe(1);
      const logout = await fetch(new URL("/v1/admin/sessions/current", origin), {
        method: "DELETE",
        headers: { authorization: `Bearer ${accessToken}` },
      });
      expect(logout.status).toBe(204);
    } finally {
      await staffApi.close();
      mock.close();
    }
  },
);

it.skipIf(!databaseUrl)(
  "proxies only bounded anonymous diagnostic data and protects aggregate reads",
  async () => {
    const seen: unknown[] = [];
    const secret = "local-diagnostics-test-secret-never-deployed";
    const worker = createServer(async (request, response) => {
      expect(request.headers.authorization).toBe(`Bearer ${secret}`);
      expect(request.headers["x-forwarded-for"]).toBeUndefined();
      let raw = "";
      for await (const chunk of request) raw += chunk;
      seen.push(JSON.parse(raw));
      response.setHeader("Content-Type", "application/json");
      response.statusCode = 202;
      response.end(JSON.stringify({ accepted: true }));
    });
    await new Promise<void>((resolve) => worker.listen(0, "127.0.0.1", resolve));
    const address = worker.address();
    if (!address || typeof address === "string") throw new Error("Expected TCP listener");
    const diagnosticApi = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl,
      DIAGNOSTICS_WORKER_URL: `http://127.0.0.1:${address.port}`,
      DIAGNOSTICS_SERVICE_SECRET: secret,
    });
    try {
      await diagnosticApi.listen(0, "127.0.0.1");
      const origin = await diagnosticApi.getUrl();
      const payload = {
        schemaVersion: 1,
        batchId: crypto.randomUUID(),
        release: "preview",
        day: "2026-12-13",
        counters: [{ surface: "startup", outcome: "success", count: 1 }],
      };
      const send = (body: string) =>
        fetch(new URL("/v1/diagnostics/batches", origin), {
          method: "POST",
          headers: { "Content-Type": "application/json", "X-Forwarded-For": "192.0.2.1" },
          body,
        });
      expect(
        (await send(JSON.stringify({ ...payload, accountId: crypto.randomUUID() }))).status,
      ).toBe(400);
      expect((await send(JSON.stringify(payload) + " ".repeat(8_192))).status).toBe(413);
      expect((await send(JSON.stringify(payload))).status).toBe(202);
      expect(seen).toEqual([payload]);
      const denied = await fetch(
        new URL("/v1/admin/diagnostics/aggregates?day=2026-12-12", origin),
      );
      expect(denied.status).toBe(401);
    } finally {
      await diagnosticApi.close();
      worker.close();
    }
  },
);
