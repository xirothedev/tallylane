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
  "grants staff access only to a verified Google account listed in ADMIN_EMAILS",
  async () => {
    const subject = crypto.randomUUID();
    const address = keys.address();
    if (!address || typeof address === "string") throw new Error("Expected TCP listener");
    const staffApi = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl,
      GOOGLE_CLIENT_ID: audience,
      GOOGLE_TEST_JWKS_URL: `http://127.0.0.1:${address.port}/keys`,
      ADMIN_EMAILS: " Admin@gmail.com ,ops@example.com",
    });
    try {
      await staffApi.listen(0, "127.0.0.1");
      const origin = await staffApi.getUrl();
      const send = (path: string, body: object) =>
        fetch(new URL(path, origin), {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(body),
        });
      const page = await fetch(new URL("/v1/admin/auth/google", origin));
      expect(page.status).toBe(200);
      expect(page.headers.get("content-security-policy")).toContain("frame-ancestors 'none'");
      expect(await page.text()).toContain(audience);

      const attempt = async (claims: Record<string, unknown>) => {
        const issued = await send("/v1/admin/auth/challenges", {});
        const { challengeId, nonce } = challengeResponseSchema.parse(await issued.json());
        const proof = await new SignJWT({
          nonce,
          email: "admin@gmail.com",
          email_verified: true,
          ...claims,
        })
          .setProtectedHeader({ alg: "RS256", kid: "fixture" })
          .setIssuer(issuer)
          .setAudience(audience)
          .setSubject(subject)
          .setIssuedAt()
          .setExpirationTime("2m")
          .sign(signingKeys.privateKey);
        return send("/v1/admin/auth/exchange", { challengeId, proof });
      };

      for (const claims of [
        { email: "someone@gmail.com" },
        { email_verified: false },
        // Listed, but neither a Gmail nor a Workspace address.
        { email: "ops@example.com" },
        { azp: "ios-presenter.apps.googleusercontent.com" },
        { nonce: "A".repeat(43) },
      ]) {
        const rejected = await attempt(claims);
        expect(rejected.status).toBe(401);
        await rejected.body?.cancel();
      }

      // Concurrent first sign-ins must both succeed, not collide on the new identity.
      for (const first of await Promise.all([attempt({}), attempt({})])) {
        expect(first.status).toBe(200);
        await first.body?.cancel();
      }
      const second = await attempt({ email: "ops@example.com", hd: "example.com" });
      expect(second.status).toBe(200);
      const { accessToken } = (await second.json()) as { accessToken: string };
      const staff = await staffApi
        .get(Database)
        .orm.public.StaffIdentity.where({
          handle: `google:${createHash("sha256").update(subject).digest("hex")}`,
        })
        .select("id")
        .first();
      const grants = await staffApi
        .get(Database)
        .orm.public.StaffPermissionGrant.where({ staffId: staff!.id })
        .select("permission")
        .all();
      expect(grants).toHaveLength(10);
      const logout = await fetch(new URL("/v1/admin/sessions/current", origin), {
        method: "DELETE",
        headers: { authorization: `Bearer ${accessToken}` },
      });
      expect(logout.status).toBe(204);
    } finally {
      await staffApi.close();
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

it.skipIf(!databaseUrl)(
  "deletes the account and its data after a fresh Google proof from the same person",
  async () => {
    const address = keys.address();
    if (!address || typeof address === "string") throw new Error("Expected TCP listener");
    // Its own instance: the shared one has spent part of its rate limit.
    const deletionApi = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl,
      GOOGLE_CLIENT_ID: audience,
      GOOGLE_TEST_JWKS_URL: `http://127.0.0.1:${address.port}/keys`,
      CRON_SECRET: "local-cron-secret-that-is-never-deployed",
    });
    try {
      await deletionApi.listen(0, "127.0.0.1");
      const origin = await deletionApi.getUrl();
      const send = (path: string, body: object, token?: string) =>
        fetch(new URL(path, origin), {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            ...(token ? { authorization: `Bearer ${token}` } : {}),
          },
          body: JSON.stringify(body),
        });
      const proofFor = (subject: string, nonce: string) =>
        new SignJWT({ nonce })
          .setProtectedHeader({ alg: "RS256", kid: "fixture" })
          .setIssuer(issuer)
          .setAudience(audience)
          .setSubject(subject)
          .setIssuedAt()
          .setExpirationTime("2m")
          .sign(signingKeys.privateKey);
      const subject = crypto.randomUUID();
      const signIn = async () => {
        const issued = await send("/v1/auth/challenges", {
          provider: "google",
          intent: "register",
        });
        const { challengeId, nonce } = challengeResponseSchema.parse(await issued.json());
        const proof = await proofFor(subject, nonce);
        const session = await send("/v1/auth/exchange", { challengeId, proof });
        return ((await session.json()) as { accessToken: string }).accessToken;
      };
      const accessToken = await signIn();
      const database = deletionApi.get(Database);
      const binding = await database.orm.public.SignInIdentity.where({ subject })
        .select("accountId")
        .first();
      const accountId = binding!.accountId;
      await database.orm.public.AccountRecord.create({
        accountId,
        id: crypto.randomUUID(),
        kind: "work",
        payload: { title: "private" },
        revision: 1,
        updatedAt: new Date(),
      });

      const prepared = await send("/v1/me/deletion-requests", { replace: true }, accessToken);
      expect(prepared.status).toBe(201);
      const { id } = (await prepared.json()) as { id: string };
      const confirm = async (claimedSubject: string) => {
        const issued = await send(
          "/v1/me/auth/challenges",
          { provider: "google", intent: "deletion_confirm", targetId: id },
          accessToken,
        );
        const { challengeId, nonce } = challengeResponseSchema.parse(await issued.json());
        const proof = await proofFor(claimedSubject, nonce);
        return send(
          `/v1/me/deletion-requests/${id}/confirm`,
          { challengeId, proof, approved: true },
          accessToken,
        );
      };

      const someoneElse = await confirm(crypto.randomUUID());
      expect(someoneElse.status).toBe(401);
      await someoneElse.body?.cancel();
      expect(await database.orm.public.AppAccount.where({ id: accountId }).first()).not.toBeNull();

      const confirmed = await confirm(subject);
      expect(confirmed.status).toBe(202);
      expect(await confirmed.json()).toMatchObject({ status: "completed" });
      expect(await database.orm.public.AppAccount.where({ id: accountId }).first()).toBeNull();
      expect(await database.orm.public.AccountRecord.where({ accountId }).first()).toBeNull();

      // The same Google account can start again, with a new App account.
      await signIn();
      const renewed = await database.orm.public.SignInIdentity.where({ subject })
        .select("accountId")
        .first();
      expect(renewed!.accountId).not.toBe(accountId);

      // A step that used up its attempts must not strand the account: the schedule retries it.
      const stranded = await signIn();
      const strandedBinding = await database.orm.public.SignInIdentity.where({ subject })
        .select("accountId")
        .first();
      const request = await send("/v1/me/deletion-requests", {}, stranded);
      const requestId = ((await request.json()) as { id: string }).id;
      const now = new Date();
      await database.orm.public.DeletionRequest.where({ id: requestId }).updateAndCount({
        confirmedAt: now,
      });
      await database.orm.public.AppAccount.where({
        id: strandedBinding!.accountId,
      }).updateAndCount({ deletionConfirmedAt: now });
      await database.orm.public.DeletionStep.createAll(
        (["provider_access", "hosted_storage", "account_data"] as const).map((kind) => ({
          requestId,
          kind,
          nextAttemptAt: now,
          state: kind === "account_data" ? ("queued" as const) : ("failed" as const),
          attempts: kind === "account_data" ? 0 : 5,
        })),
      );

      const scheduled = (authorization: string) =>
        fetch(new URL("/internal/maintenance", origin), { headers: { authorization } });
      expect((await scheduled("Bearer wrong")).status).toBe(401);
      expect((await scheduled("Bearer local-cron-secret-that-is-never-deployed")).status).toBe(204);
      expect(
        await database.orm.public.AppAccount.where({ id: strandedBinding!.accountId }).first(),
      ).toBeNull();
    } finally {
      await deletionApi.close();
    }
  },
);
