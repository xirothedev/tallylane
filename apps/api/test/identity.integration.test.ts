import { execFileSync } from "node:child_process";
import { ok } from "node:assert/strict";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { SignJWT } from "jose";
import {
  challengeResponseSchema,
  deletionStatusSchema,
  profileSchema,
  sessionSchema,
} from "@tallylane/contracts";
import { Database } from "../src/database.js";
import { readConfiguration } from "../src/configuration.js";
import { credentialHash } from "../src/identity/credentials.js";
import {
  exportDeletionEvidence,
  reconcileDeletionEvidence,
} from "../src/deletion/deletion-recovery.js";
import type { SyntheticCleanup } from "../src/deletion/deletion-worker.js";
import { createApi } from "../src/bootstrap.js";
import { verifyCompiledRuntime } from "./compiled-runtime.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const proofSecret = "synthetic-integration-secret-not-used-outside-tests";

describe.skipIf(!databaseUrl)("synthetic App account and session HTTP contract", () => {
  let app: Awaited<ReturnType<typeof createApi>>;
  let baseUrl: string;
  let seconds = 0;
  let cleanup: SyntheticCleanup = async () => {};

  beforeEach(async () => {
    seconds = 0;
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
      (kind, id, signal) => cleanup(kind, id, signal),
    );
    await app.listen(0, "127.0.0.1");
    baseUrl = await app.getUrl();
  });

  afterEach(async () => app?.close());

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
      .setIssuedAt(Math.floor(Date.now() / 1_000) - 60)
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
      signInMethods: [{ id: expect.any(String), provider: "google", original: true }],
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

  it("stages a verified candidate and requires fresh Original sign-in method proof to link", async () => {
    const apple = crypto.randomUUID();
    const google = crypto.randomUUID();
    const original = await exchange(await prepare("apple", "register", apple));
    const base = "/v1/me/sign-in-links";
    const candidate = await protectedProof(
      original.accessToken,
      "link_candidate",
      "google",
      google,
    );
    expect((await post("/v1/auth/exchange", candidate)).status).toBe(401);
    const staged = await protectedRequest(original.accessToken, base, candidate);
    expect(staged.status).toBe(201);
    const { id } = (await staged.json()) as { id: string };
    expect(
      await (await protectedRequest(original.accessToken, base + "/" + id)).json(),
    ).toMatchObject({ status: "pending" });
    expect(
      (await post("/v1/auth/exchange", await prepare("google", "sign_in", google))).status,
    ).toBe(409);
    const proof = await protectedProof(original.accessToken, "link_confirm", "apple", apple, id);
    const confirmed = await protectedRequest(original.accessToken, base + "/" + id + "/confirm", {
      ...proof,
      approved: true,
    });
    expect(confirmed.status).toBe(200);
    expect(await confirmed.json()).toMatchObject({ id, status: "confirmed" });
    const secondary = await exchange(await prepare("google", "sign_in", google));
    expect(await accountId(secondary.accessToken)).toBe(await accountId(original.accessToken));
  });

  it("recovers a confirmed deletion with a receipt after the confirmation response is lost", async () => {
    const subject = crypto.randomUUID();
    const original = await exchange(await prepare("apple", "register", subject));
    const account = await accountId(original.accessToken);
    const response = await protectedRequest(original.accessToken, "/v1/me/deletion-requests", {});
    expect(response.status).toBe(201);
    const { id, receipt } = (await response.json()) as { id: string; receipt: string };
    const route = "/v1/deletion-requests/" + id;
    const before = await protectedRequest(receipt, route);
    expect(before.status).toBe(200);
    expect(await before.json()).toMatchObject({ id, status: "awaiting_confirmation" });
    const approval = await protectedProof(
      original.accessToken,
      "deletion_confirm",
      "apple",
      subject,
      id,
    );
    const confirmed = await protectedRequest(
      original.accessToken,
      "/v1/me/deletion-requests/" + id + "/confirm",
      { ...approval, approved: true },
    );
    expect(confirmed.status).toBe(202);
    await confirmed.body?.cancel();
    expect((await profile(original.accessToken)).status).toBe(401);
    expect((await protectedRequest(original.accessToken, route)).status).toBe(401);
    await expect
      .poll(
        async () =>
          deletionStatusSchema.parse(await (await protectedRequest(receipt, route)).json()).status,
      )
      .toBe("completed");
    seconds += 1;
    const replacement = await exchange(await prepare("apple", "register", subject));
    expect(await accountId(replacement.accessToken)).not.toBe(account);
  });

  it("revokes secondary sessions even when unlink and refresh race", async () => {
    const apple = crypto.randomUUID();
    const google = crypto.randomUUID();
    const original = await exchange(await prepare("apple", "register", apple));
    const base = "/v1/me/sign-in-links";
    const candidate = await protectedProof(
      original.accessToken,
      "link_candidate",
      "google",
      google,
    );
    const staged = await protectedRequest(original.accessToken, base, candidate);
    expect(staged.status).toBe(201);
    const { id } = (await staged.json()) as { id: string };
    const proof = await protectedProof(original.accessToken, "link_confirm", "apple", apple, id);
    expect(
      (
        await protectedRequest(original.accessToken, base + "/" + id + "/confirm", {
          ...proof,
          approved: true,
        })
      ).status,
    ).toBe(200);
    const secondary = await exchange(await prepare("google", "sign_in", google));
    const summary = profileSchema.parse(await (await profile(original.accessToken)).json());
    const binding = summary.signInMethods.find((method) => !method.original);
    ok(binding);
    const unlink = await protectedProof(original.accessToken, "unlink", "apple", apple, binding.id);
    const [removed, refreshed] = await Promise.all([
      protectedRequest(original.accessToken, "/v1/me/sign-in-methods/" + binding.id + "/unlink", {
        ...unlink,
        approved: true,
      }),
      post("/v1/sessions/refresh", { refreshToken: secondary.refreshToken }),
    ]);
    expect(removed.status).toBe(204);
    expect((await profile(secondary.accessToken)).status).toBe(401);
    if (refreshed.ok) {
      const rotated = sessionSchema.parse(await refreshed.json());
      expect((await profile(rotated.accessToken)).status).toBe(401);
      expect(
        (await post("/v1/sessions/refresh", { refreshToken: rotated.refreshToken })).status,
      ).toBe(401);
    } else {
      expect(refreshed.status).toBe(401);
    }
    expect(
      profileSchema.parse(await (await profile(original.accessToken)).json()).signInMethods,
    ).toEqual(summary.signInMethods.filter((method) => method.original));
  });

  it("resolves a registration racing link confirmation to a single binding", async () => {
    const apple = crypto.randomUUID();
    const google = crypto.randomUUID();
    const original = await exchange(await prepare("apple", "register", apple));
    const base = "/v1/me/sign-in-links";
    const candidate = await protectedProof(
      original.accessToken,
      "link_candidate",
      "google",
      google,
    );
    const staged = await protectedRequest(original.accessToken, base, candidate);
    expect(staged.status).toBe(201);
    const { id } = (await staged.json()) as { id: string };
    const proof = await protectedProof(original.accessToken, "link_confirm", "apple", apple, id);
    const registration = await prepare("google", "register", google);
    const [linked, registered] = await Promise.all([
      protectedRequest(original.accessToken, base + "/" + id + "/confirm", {
        ...proof,
        approved: true,
      }),
      exchange(registration),
    ]);
    const originalId = await accountId(original.accessToken);
    const googleId = await accountId(registered.accessToken);
    expect([200, 409]).toContain(linked.status);
    expect(googleId === originalId).toBe(linked.status === 200);
    expect(
      await (await protectedRequest(original.accessToken, base + "/" + id)).json(),
    ).toMatchObject({ status: linked.status === 200 ? "confirmed" : "conflict" });
  });

  it("reclaims interrupted cleanup from another worker and fences a racing sign-in", async () => {
    const subject = crypto.randomUUID();
    const original = await exchange(await prepare("apple", "register", subject));
    const response = await protectedRequest(original.accessToken, "/v1/me/deletion-requests", {});
    const { id, receipt } = (await response.json()) as { id: string; receipt: string };
    const proof = await protectedProof(
      original.accessToken,
      "deletion_confirm",
      "apple",
      subject,
      id,
    );
    const signIn = await prepare("apple", "sign_in", subject);
    const waiting = Promise.withResolvers<string>();
    const interrupted = Promise.withResolvers<void>();
    cleanup = async (_kind, stepId) => {
      waiting.resolve(stepId);
      await interrupted.promise;
    };
    let replacement: Awaited<ReturnType<typeof createApi>> | undefined;
    try {
      const [confirmation, exchanged] = await Promise.all([
        protectedRequest(original.accessToken, "/v1/me/deletion-requests/" + id + "/confirm", {
          ...proof,
          approved: true,
        }),
        post("/v1/auth/exchange", signIn),
      ]);
      expect(confirmation.status).toBe(202);
      if (exchanged.ok)
        expect(
          (await profile(sessionSchema.parse(await exchanged.json()).accessToken)).status,
        ).toBe(401);
      else expect(exchanged.status).toBe(401);
      const stepId = await waiting.promise;
      const retried = Promise.withResolvers<void>();
      replacement = await createApi(
        { API_ENV: "test", DATABASE_URL: databaseUrl, SYNTHETIC_PROOF_SECRET: proofSecret },
        () => new Date(Date.now() + (seconds + 32) * 1_000),
        async (_kind, attemptId) => {
          if (attemptId === stepId) retried.resolve();
        },
      );
      await replacement.listen(0, "127.0.0.1");
      await retried.promise;
      const route = "/v1/deletion-requests/" + id;
      await expect
        .poll(
          async () =>
            deletionStatusSchema.parse(await (await protectedRequest(receipt, route)).json())
              .status,
        )
        .toBe("completed");
    } finally {
      interrupted.resolve();
      cleanup = async () => {};
      await replacement?.close();
    }
  });

  it("shows terminal cleanup failure and prevents reuse of the affected identity", async () => {
    const subject = crypto.randomUUID();
    const owner = await exchange(await prepare("apple", "register", subject));
    const preparation = await protectedRequest(owner.accessToken, "/v1/me/deletion-requests", {});
    const { id, receipt } = (await preparation.json()) as { id: string; receipt: string };
    const approval = await protectedProof(
      owner.accessToken,
      "deletion_confirm",
      "apple",
      subject,
      id,
    );
    let failures = 0;
    cleanup = async (kind) => {
      if (kind !== "provider_access") return;
      failures += 1;
      throw new Error("Synthetic provider outage");
    };
    try {
      const result = await protectedRequest(
        owner.accessToken,
        "/v1/me/deletion-requests/" + id + "/confirm",
        { ...approval, approved: true },
      );
      expect(result.status).toBe(202);
      for (const [index, delay] of [1, 2, 4, 8, 0].entries()) {
        await expect.poll(() => failures).toBe(index + 1);
        seconds += delay;
      }
      const route = "/v1/deletion-requests/" + id;
      await expect
        .poll(async () =>
          deletionStatusSchema.parse(await (await protectedRequest(receipt, route)).json()),
        )
        .toMatchObject({
          status: "failed",
          steps: expect.arrayContaining([
            { kind: "provider_access", status: "failed" },
            { kind: "account_data", status: "pending" },
          ]),
        });
      expect(
        (await post("/v1/auth/exchange", await prepare("apple", "register", subject))).status,
      ).toBe(401);
    } finally {
      cleanup = async () => {};
    }
  });

  it("keeps a restored database fenced until external deletion evidence is reconciled", async () => {
    ok(databaseUrl);
    const admin = new Database(readConfiguration({ DATABASE_URL: databaseUrl }));
    const name = "api_snapshot_" + crypto.randomUUID().replaceAll("-", "");
    const restoredName = name + "_restore";
    const source = new URL(databaseUrl);
    source.pathname = "/" + name;
    const restored = new URL(source);
    restored.pathname = "/" + restoredName;
    const previousUrl = baseUrl;
    const environment = { API_ENV: "test", SYNTHETIC_PROOF_SECRET: proofSecret };
    let instance: Awaited<ReturnType<typeof createApi>> | undefined;
    let restoreDatabase: Database | undefined;
    try {
      await admin.$executeRawUnsafe('CREATE DATABASE "' + name + '"');
      execFileSync(process.execPath, ["x", "--bun", "prisma", "migrate", "deploy"], {
        cwd: new URL("..", import.meta.url),
        env: { ...process.env, DATABASE_URL: source.href },
        stdio: "pipe",
      });
      const sourceConfig = { ...environment, DATABASE_URL: source.href };
      instance = await createApi(sourceConfig);
      await instance.listen(0, "127.0.0.1");
      baseUrl = await instance.getUrl();
      const subject = crypto.randomUUID();
      const original = await exchange(await prepare("apple", "register", subject));
      const originalId = await accountId(original.accessToken);
      const oldRegistration = await prepare("apple", "register", subject);
      const lateSubject = crypto.randomUUID();
      const lateRegistration = await prepare("apple", "register", lateSubject);
      await instance.close();
      instance = undefined;
      await admin.$executeRawUnsafe(
        'CREATE DATABASE "' + restoredName + '" TEMPLATE "' + name + '"',
      );

      instance = await createApi(sourceConfig);
      await instance.listen(0, "127.0.0.1");
      baseUrl = await instance.getUrl();
      const late = await exchange(lateRegistration);
      const lateId = await accountId(late.accessToken);
      const latePreparation = await protectedRequest(
        late.accessToken,
        "/v1/me/deletion-requests",
        {},
      );
      const lateDeletion = (await latePreparation.json()) as { id: string; receipt: string };
      const lateApproval = await protectedProof(
        late.accessToken,
        "deletion_confirm",
        "apple",
        lateSubject,
        lateDeletion.id,
      );
      expect(
        (
          await protectedRequest(
            late.accessToken,
            "/v1/me/deletion-requests/" + lateDeletion.id + "/confirm",
            { ...lateApproval, approved: true },
          )
        ).status,
      ).toBe(202);
      const prepared = await protectedRequest(original.accessToken, "/v1/me/deletion-requests", {});
      const { id, receipt } = (await prepared.json()) as { id: string; receipt: string };
      const approval = await protectedProof(
        original.accessToken,
        "deletion_confirm",
        "apple",
        subject,
        id,
      );
      expect(
        (
          await protectedRequest(
            original.accessToken,
            "/v1/me/deletion-requests/" + id + "/confirm",
            { ...approval, approved: true },
          )
        ).status,
      ).toBe(202);
      const evidence = await exportDeletionEvidence(instance.get(Database));
      const digest = await credentialHash(evidence);
      await instance.close();
      instance = undefined;

      const restoreMode = {
        ...environment,
        DATABASE_URL: restored.href,
        DELETION_RECOVERY_MODE: "restore",
      };
      instance = await createApi(restoreMode);
      await instance.listen(0, "127.0.0.1");
      expect((await fetch(new URL("/ready", await instance.getUrl()))).status).toBe(503);
      await instance.close();
      instance = undefined;

      const recoveryConfig = {
        ...restoreMode,
        DELETION_RECOVERY_DIGEST: digest,
      };
      instance = await createApi(recoveryConfig);
      await instance.listen(0, "127.0.0.1");
      baseUrl = await instance.getUrl();
      expect((await fetch(new URL("/ready", baseUrl))).status).toBe(503);
      expect((await profile(original.accessToken)).status).toBe(503);
      restoreDatabase = new Database(readConfiguration(recoveryConfig));
      await expect(reconcileDeletionEvidence(restoreDatabase, "{}", digest)).rejects.toThrow(
        "digest mismatch",
      );
      expect((await fetch(new URL("/ready", baseUrl))).status).toBe(503);
      await reconcileDeletionEvidence(restoreDatabase, evidence, digest);
      expect((await fetch(new URL("/ready", baseUrl))).status).toBe(200);
      expect((await profile(original.accessToken)).status).toBe(401);
      expect((await post("/v1/auth/exchange", oldRegistration)).status).toBe(401);
      await expect
        .poll(
          async () =>
            deletionStatusSchema.parse(
              await (await protectedRequest(receipt, "/v1/deletion-requests/" + id)).json(),
            ).status,
        )
        .toBe("completed");
      const fresh = await exchange(await prepare("apple", "register", subject));
      expect(await accountId(fresh.accessToken)).not.toBe(originalId);
      expect((await post("/v1/auth/exchange", lateRegistration)).status).toBe(401);
      await expect
        .poll(
          async () =>
            deletionStatusSchema.parse(
              await (
                await protectedRequest(
                  lateDeletion.receipt,
                  "/v1/deletion-requests/" + lateDeletion.id,
                )
              ).json(),
            ).status,
        )
        .toBe("completed");
      const repeated = await exchange(await prepare("apple", "register", lateSubject));
      expect(await accountId(repeated.accessToken)).not.toBe(lateId);
    } finally {
      baseUrl = previousUrl;
      await instance?.close();
      await restoreDatabase?.$disconnect();
      await admin.$executeRawUnsafe('DROP DATABASE IF EXISTS "' + restoredName + '"');
      await admin.$executeRawUnsafe('DROP DATABASE IF EXISTS "' + name + '"');
      await admin.$disconnect();
    }
  }, 20_000);

  function protectedRequest(
    token: string,
    path: string,
    body?: object,
    method = body ? "POST" : "GET",
  ) {
    return fetch(new URL(path, baseUrl), {
      method,
      headers: {
        Authorization: `Bearer ${token}`,
        ...(body && { "Content-Type": "application/json" }),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  }

  async function protectedProof(
    token: string,
    intent: string,
    provider: "apple" | "google",
    subject: string,
    targetId?: string,
  ) {
    const response = await protectedRequest(token, "/v1/me/auth/challenges", {
      intent,
      provider,
      targetId,
    });
    expect(response.status).toBe(201);
    const { challengeId, nonce } = challengeResponseSchema.parse(await response.json());
    const proof = await new SignJWT({ nonce, intent })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer(`urn:tallylane:synthetic:${provider}`)
      .setAudience("tallylane-api:local")
      .setSubject(subject)
      .setIssuedAt(Math.floor(Date.now() / 1_000) - 60)
      .setExpirationTime("10m")
      .sign(new TextEncoder().encode(proofSecret));
    return { challengeId, proof };
  }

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
    await verifyCompiledRuntime(databaseUrl, proofSecret, async (compiledUrl) => {
      const previous = baseUrl;
      baseUrl = compiledUrl;
      try {
        const apple = crypto.randomUUID();
        const google = crypto.randomUUID();
        const owner = await exchange(await prepare("apple", "register", apple));
        const candidate = await protectedProof(
          owner.accessToken,
          "link_candidate",
          "google",
          google,
        );
        const links = "/v1/me/sign-in-links";
        const proposal = await protectedRequest(owner.accessToken, links, candidate);
        expect(proposal.status).toBe(201);
        const { id } = (await proposal.json()) as { id: string };
        const proof = await protectedProof(owner.accessToken, "link_confirm", "apple", apple, id);
        expect(
          (
            await protectedRequest(owner.accessToken, links + "/" + id + "/confirm", {
              ...proof,
              approved: true,
            })
          ).status,
        ).toBe(200);
        const deletion = await protectedRequest(owner.accessToken, "/v1/me/deletion-requests", {});
        expect(deletion.status).toBe(201);
        const prepared = (await deletion.json()) as { id: string; receipt: string };
        const approval = await protectedProof(
          owner.accessToken,
          "deletion_confirm",
          "apple",
          apple,
          prepared.id,
        );
        expect(
          (
            await protectedRequest(
              owner.accessToken,
              "/v1/me/deletion-requests/" + prepared.id + "/confirm",
              { ...approval, approved: true },
            )
          ).status,
        ).toBe(202);
        const status = await protectedRequest(
          prepared.receipt,
          "/v1/deletion-requests/" + prepared.id,
        );
        expect(status.status).toBe(200);
        expect(status.headers.get("cache-control")).toBe("no-store");
        expect((await profile(owner.accessToken)).status).toBe(401);
      } finally {
        baseUrl = previous;
      }
    });
  }, 7_000);
});
