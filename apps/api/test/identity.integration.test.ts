import { execFileSync } from "node:child_process";
import { Pool } from "pg";
import { ok } from "node:assert/strict";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { SignJWT } from "jose";
import {
  apiErrorSchema,
  challengeResponseSchema,
  connectorLinkSchema,
  connectorListSchema,
  deletionStatusSchema,
  profileSchema,
  sessionSchema,
  skillListSchema,
  type CloudAutomationPreview,
  type CloudAutomationReply,
} from "@tallylane/contracts";
import { Database } from "../src/database.js";
import { readLlmConfiguration } from "../src/llm-configuration.js";

async function adminSql(url: string, statement: string) {
  const pool = new Pool({ connectionString: url });
  try {
    await pool.query(statement);
  } finally {
    await pool.end();
  }
}

async function createStaffWithPermissions(
  database: Database,
  permissions: readonly {
    permission: typeof import("../src/prisma/db.js").db.nativeEnums.public.StaffPermission.Value;
  }[],
) {
  const staff = await database.orm.public.StaffIdentity.create({ handle: crypto.randomUUID() });
  if (permissions.length) {
    await database.orm.public.StaffPermissionGrant.createAll(
      permissions.map(({ permission }) => ({ staffId: staff.id, permission })),
    );
  }
  return staff;
}

import { readConfiguration } from "../src/configuration.js";
import { credentialHash } from "../src/identity/credentials.js";
import {
  exportDeletionEvidence,
  reconcileDeletionEvidence,
} from "../src/deletion/deletion-recovery.js";
import { DeletionWorker, type SyntheticCleanup } from "../src/deletion/deletion-worker.js";
import { SupportRetention } from "../src/support/support-retention.js";
import { createApi } from "../src/bootstrap.js";
import { verifyCompiledRuntime } from "./compiled-runtime.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const proofSecret = "synthetic-integration-secret-not-used-outside-tests";
const staffSecret = "synthetic-staff-secret-not-used-outside-tests";

async function automationEvents(response: Response) {
  const text = await response.text();
  return text
    .trim()
    .split("\n\n")
    .filter(Boolean)
    .map((block) => {
      const lines = block.split("\n");
      const event = lines.find((line) => line.startsWith("event: "))?.slice(7);
      const data = lines.find((line) => line.startsWith("data: "))?.slice(6);
      return { event, data: data ? JSON.parse(data) : undefined };
    });
}

const synthetic = { name: "Synthetic Model", host: "synthetic.test" };

describe.skipIf(!databaseUrl)("synthetic App account and session HTTP contract", () => {
  let app: Awaited<ReturnType<typeof createApi>>;
  let baseUrl: string;
  let seconds = 0;
  let start: number;
  let cleanup: SyntheticCleanup = async () => {};
  let automationCalls: object[];
  let automationOutput: unknown;

  beforeEach(async () => {
    seconds = 0;
    start = Date.now();
    automationCalls = [];
    automationOutput = { kind: "draft", title: "Review groceries", instructions: "Review weekly." };
    app = await createApi(
      {
        API_ENV: "test",
        DATABASE_URL: databaseUrl,
        SYNTHETIC_PROOF_SECRET: proofSecret,
        SYNTHETIC_STAFF_PROOF_SECRET: staffSecret,
        CHALLENGE_TTL_SECONDS: "5",
        ACCESS_TTL_SECONDS: "10",
        REFRESH_TTL_SECONDS: "60",
      },
      () => new Date(start + seconds * 1_000),
      (kind, id, signal) => cleanup(kind, id, signal),
      {
        disclosure: synthetic,
        async *stream(input: object) {
          automationCalls.push(input);
          const output = await automationOutput;
          yield { type: "partial", reply: output as CloudAutomationPreview };
          yield { type: "final", reply: output as CloudAutomationReply };
        },
      },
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
    const issuedAt = Math.floor(start / 1_000) + seconds;
    const proof = await new SignJWT({ nonce, intent, email: "same@example.invalid" })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer(`urn:tallylane:synthetic:${provider}`)
      .setAudience("tallylane-api:local")
      .setSubject(subject)
      .setIssuedAt(issuedAt - 60)
      .setExpirationTime(expiration === "10m" ? issuedAt + 600 : expiration)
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

  function requestAutomation(token: string | undefined, body: object) {
    return fetch(new URL("/v1/me/cloud-ai/automation-draft", baseUrl), {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify(body),
    });
  }

  it("lists connectors and skills for a signed-in account and keeps linking unavailable", async () => {
    const session = await exchange(await prepare("apple", "register", "connector-http-test"));
    const headers = { Authorization: `Bearer ${session.accessToken}` };
    const listed = await fetch(new URL("/v1/me/connectors", baseUrl), { headers });
    expect(listed.status).toBe(200);
    expect(listed.headers.get("cache-control")).toBe("no-store");
    const connectors = connectorListSchema.parse(await listed.json());
    expect(connectors.connectors.map((item) => item.id)).toEqual([
      "google-drive",
      "google-calendar",
      "context7",
    ]);
    expect(connectors.connectors.every((item) => item.status === "unavailable")).toBe(true);

    const skills = await fetch(new URL("/v1/me/skills", baseUrl), { headers });
    expect(skills.status).toBe(200);
    expect(skills.headers.get("cache-control")).toBe("no-store");
    expect(skillListSchema.parse(await skills.json()).skills).toEqual([]);

    const refused = await fetch(new URL("/v1/me/connectors/context7/link", baseUrl), {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify({ approved: true, disclosure: "connector-link-v1" }),
    });
    expect(refused.status).toBe(503);
    expect(apiErrorSchema.parse(await refused.json()).code).toBe("UNAVAILABLE");

    const revoked = await fetch(new URL("/v1/me/connectors/context7/revoke", baseUrl), {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: "{}",
    });
    expect(revoked.status).toBe(200);
    expect(connectorLinkSchema.parse(await revoked.json()).status).toBe("unavailable");
  });

  it("sends only an explicitly permitted Automation draft request through the App API", async () => {
    const session = await exchange(await prepare("apple", "register", "cloud-draft-test"));
    const input = {
      operation: "draft",
      locale: "vi-VN",
      answers: ["Xem lại tiền đi chợ mỗi tuần"],
    };
    const consent = { provider: synthetic, approved: true };
    const disclosed = await fetch(new URL("/v1/me/cloud-ai/provider", baseUrl), {
      headers: { Authorization: `Bearer ${session.accessToken}` },
    });
    expect(await disclosed.json()).toEqual(synthetic);
    const send = (body: object) => requestAutomation(session.accessToken, body);
    expect((await requestAutomation(undefined, { input, consent })).status).toBe(401);
    expect((await send({ input, consent: { ...consent, approved: false } })).status).toBe(403);
    expect(
      (await send({ input, consent: { ...consent, provider: { ...synthetic, name: "Other" } } }))
        .status,
    ).toBe(403);
    expect(
      (await send({ input, consent: { ...consent, provider: { ...synthetic, host: "x.test" } } }))
        .status,
    ).toBe(403);
    expect((await send({ input, consent, ledger: [] })).status).toBe(400);
    expect(
      (await send({ input: { ...input, answers: ["x".repeat(17_000)] }, consent })).status,
    ).toBe(413);
    expect(
      (await send({ input: { ...input, answers: ["x".repeat(1_501)] }, consent })).status,
    ).toBe(400);
    expect(automationCalls).toEqual([]);

    const result = await send({ input, consent });
    expect(result.status).toBe(200);
    expect(result.headers.get("cache-control")).toBe("no-store");
    expect(result.headers.get("content-type")).toContain("text/event-stream");
    expect((await automationEvents(result)).at(-1)).toEqual({
      event: "final",
      data: { type: "final", reply: automationOutput },
    });
    expect(automationCalls).toEqual([input]);

    const revision = {
      operation: "revise",
      locale: "vi-VN",
      title: "Review groceries",
      instructions: "Review weekly.",
      request: "Chuyển sang thứ Sáu",
    };
    automationOutput = { kind: "draft", title: "Review groceries", instructions: "Review Friday." };
    const revised = await send({ input: revision, consent });
    expect(revised.status).toBe(200);
    expect((await automationEvents(revised)).at(-1)).toEqual({
      event: "final",
      data: { type: "final", reply: automationOutput },
    });
    automationOutput = { kind: "question", question: "Which day?" };
    const rejectedRevision = await send({ input: revision, consent });
    expect(rejectedRevision.status).toBe(200);
    expect((await automationEvents(rejectedRevision)).at(-1)).toEqual({
      event: "error",
      data: { type: "error", code: "UNAVAILABLE" },
    });

    automationOutput = { ...(automationOutput as object), approved: true };
    const rejectedOutput = await send({ input, consent });
    expect(rejectedOutput.status).toBe(200);
    expect((await automationEvents(rejectedOutput)).at(-1)).toEqual({
      event: "error",
      data: { type: "error", code: "UNAVAILABLE" },
    });
    expect((await profile(session.accessToken, "DELETE")).status).toBe(204);
    expect((await send({ input, consent })).status).toBe(401);
    expect(automationCalls).toEqual([input, revision, revision, input]);
  });

  it.skipIf(process.env.LLM_EVAL_LIVE !== "1")(
    "uses the configured LLM through the authenticated App API",
    async () => {
      const session = await exchange(await prepare("apple", "register", "live-llm-synthetic"));
      const live = await createApi(
        {
          API_ENV: "test",
          DATABASE_URL: databaseUrl,
          SYNTHETIC_PROOF_SECRET: proofSecret,
          LLM_PROVIDER: process.env.LLM_PROVIDER,
          LLM_API_KEY: process.env.LLM_API_KEY,
          LLM_MODEL: process.env.LLM_MODEL,
          LLM_BASE_URL: process.env.LLM_BASE_URL,
          LLM_PROVIDER_NAME: process.env.LLM_PROVIDER_NAME,
          ACCESS_TTL_SECONDS: "30",
        },
        () => new Date(start),
      );
      try {
        await live.listen(0, "127.0.0.1");
        const result = await fetch(
          new URL("/v1/me/cloud-ai/automation-draft", await live.getUrl()),
          {
            method: "POST",
            headers: {
              Authorization: `Bearer ${session.accessToken}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              input: {
                operation: "draft",
                locale: "vi-VN",
                answers: ["Nhắc xem tiền ăn trưa lúc 19:00 mỗi thứ Sáu."],
              },
              consent: {
                provider: readLlmConfiguration(process.env as Record<string, string>)!.disclosure,
                approved: true,
              },
            }),
          },
        );
        expect(result.status).toBe(200);
        expect((await automationEvents(result)).at(-1)).toMatchObject({
          event: "final",
          data: { reply: { kind: "draft", title: expect.any(String) } },
        });
      } finally {
        await live.close();
      }
    },
    60_000,
  );

  it("keeps the account's inference slot until the provider stream settles", async () => {
    const session = await exchange(await prepare("apple", "register", "slow-cloud-draft-test"));
    const body = {
      input: { operation: "draft", locale: "vi-VN", answers: ["Nhắc xem lại chi tiêu"] },
      consent: { provider: synthetic, approved: true },
    };
    const reply = automationOutput;
    const slowProvider = Promise.withResolvers<unknown>();
    automationOutput = slowProvider.promise;
    const first = requestAutomation(session.accessToken, body);
    try {
      await vi.waitFor(() => expect(automationCalls).toEqual([body.input]));
      expect((await requestAutomation(session.accessToken, body)).status).toBe(409);
    } finally {
      automationOutput = reply;
      slowProvider.resolve(reply);
    }
    const completed = await first;
    expect(completed.status).toBe(200);
    expect((await automationEvents(completed)).at(-1)).toMatchObject({ event: "final" });
    expect((await requestAutomation(session.accessToken, body)).status).toBe(200);
    expect(automationCalls).toEqual([body.input, body.input]);
  }, 20_000);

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
    const responses = await Promise.all(
      Array.from({ length: 8 }, () => post("/v1/sessions/refresh", payload)),
    );
    expect(responses.map((response) => response.status).sort()).toEqual([
      200,
      ...Array<number>(7).fill(401),
    ]);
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

  it("purges expired sign-in state and keeps live rows and confirmed deletions", async () => {
    const { orm } = app.get(Database);
    const attempt = await prepare("google", "register", crypto.randomUUID());
    const session = await exchange(attempt);
    const owner = await accountId(session.accessToken);
    const at = (offset: number) => new Date(start + offset * 1_000);
    const link = (expiresAt: Date, provider: "apple" | "google") =>
      orm.public.PendingSignInLink.create({
        accountId: owner,
        provider,
        candidateKey: "a".repeat(64),
        issuer: "issuer",
        subject: "subject",
        expiresAt,
      });
    const expiredLink = await link(at(-1), "apple");
    const oldLink = await link(at(-8 * 24 * 60 * 60), "google");
    const deletion = (confirmedAt: Date | null) =>
      orm.public.DeletionRequest.create({
        accountId: crypto.randomUUID(),
        expiresAt: at(-1),
        confirmedAt,
      });
    const abandoned = await deletion(null);
    const confirmed = await deletion(at(-10));
    const retention = app.get(SupportRetention);

    // Other suites leave expired rows behind, and each pass handles one batch.
    await vi.waitFor(
      async () => {
        await retention.purge();
        expect(await orm.public.PendingSignInLink.where({ id: oldLink.id }).first()).toBeNull();
        expect(await orm.public.DeletionRequest.where({ id: abandoned.id }).first()).toBeNull();
      },
      { timeout: 4_000 },
    );
    expect(await orm.public.PendingSignInLink.where({ id: expiredLink.id }).first()).toMatchObject({
      status: "expired",
      issuer: null,
      subject: null,
    });
    expect(await orm.public.DeletionRequest.where({ id: confirmed.id }).first()).not.toBeNull();
    expect((await profile(session.accessToken)).status).toBe(200);

    seconds += 61;
    await vi.waitFor(
      async () => {
        await retention.purge();
        expect(await orm.public.AppSession.where({ accountId: owner }).all()).toEqual([]);
        expect(
          await orm.public.AuthChallenge.where({ id: attempt.challengeId }).first(),
        ).toBeNull();
      },
      { timeout: 4_000 },
    );
    await orm.public.DeletionRequest.where({ id: confirmed.id }).deleteAll();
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
        async () => {
          await app.get(DeletionWorker).runOne();
          return deletionStatusSchema.parse(await (await protectedRequest(receipt, route)).json())
            .status;
        },
        { timeout: 5_000 },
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

  it("applies a rollout revision once and isolates operations and support audit grants", async () => {
    const staff = await createStaffWithPermissions(app.get(Database), [
      { permission: "read_operations" },
      { permission: "change_rollout" },
      { permission: "read_operations_audit" },
    ]);
    const token = await staffSignIn(await prepareStaff(staff.handle));
    expect((await protectedRequest(token, "/v1/admin/service-status")).status).toBe(200);
    expect((await protectedRequest(token, "/v1/admin/audit-events?domain=support")).status).toBe(
      403,
    );
    const initial = await fetch(new URL("/v1/capabilities", baseUrl));
    const capabilities = (await initial.json()) as {
      rollout: { capability: string; revision: number }[];
      cloudAutomation: { available: boolean };
    };
    expect(capabilities.cloudAutomation).toEqual({ available: false });
    const [capability] = capabilities.rollout;
    const command = {
      capability: capability.capability,
      revision: capability.revision,
      key: crypto.randomUUID(),
      approved: true,
      reason: "incident_response",
      command: { action: "pause" },
    };
    const responses = await Promise.all(
      [1, 2].map(() => protectedRequest(token, "/v1/admin/rollout", command)),
    );
    expect(responses.map(({ status }) => status)).toEqual([200, 200]);
    for (const response of responses)
      expect(await response.json()).toMatchObject({
        enabled: false,
        revision: capability.revision + 1,
      });
    const stale = await protectedRequest(token, "/v1/admin/rollout", {
      ...command,
      key: crypto.randomUUID(),
    });
    expect(stale.status).toBe(409);
    const denied = await protectedRequest(token, "/v1/admin/rollout", {
      ...command,
      key: crypto.randomUUID(),
      revision: capability.revision + 1,
      command: { action: "enable", minutes: 1 },
    });
    expect(denied.status).toBe(403);
    const audit = await protectedRequest(token, "/v1/admin/audit-events?domain=operations");
    expect(await audit.json()).toMatchObject({
      items: expect.arrayContaining([
        expect.objectContaining({ actor: staff.id, action: "rollout_change", outcome: "paused" }),
      ]),
    });
  });

  it("requires staff verification and fresh secondary proof before supported deletion", async () => {
    const { accessToken, google, secondary } = await accountWithSecondary();
    const opened = await submitSupport(
      accessToken,
      await protectedProof(accessToken, "support_deletion_open", "google", google, secondary.id),
    );
    expect(opened.status).toBe(201);
    const { reference } = (await opened.json()) as { reference: string };
    const preparePath = "/v1/me/deletion-requests";
    expect(
      (await protectedRequest(accessToken, preparePath, { supportReference: reference })).status,
    ).toBe(404);
    const staff = await createStaffWithPermissions(app.get(Database), [
      { permission: "verify_support_case" },
      { permission: "assign_support_case" },
      { permission: "read_support_queue" },
    ]);
    const staffToken = await staffSignIn(await prepareStaff(staff.handle));
    const decisionInput = { reference, decision: "verify", reason: "eligible_secondary_proof" };
    const decisionPath = "/v1/admin/support-requests/decision";
    expect((await protectedRequest(staffToken, decisionPath, decisionInput)).status).toBe(404);
    const assigned = await protectedRequest(staffToken, "/v1/admin/support-requests/assignment", {
      reference,
    });
    expect(assigned.status).toBe(204);
    const queue = await protectedRequest(staffToken, "/v1/admin/support-requests");
    expect(queue.status).toBe(200);
    expect(await queue.json()).toMatchObject({ items: [{ reference, status: "open" }] });
    const scopedAccount = await protectedRequest(
      staffToken,
      `/v1/admin/support-requests/${reference}/account`,
    );
    expect(await scopedAccount.json()).toEqual({
      reference,
      state: "active",
      methods: [
        { provider: "apple", original: true },
        { provider: "google", original: false },
      ],
    });
    const decision = await protectedRequest(staffToken, "/v1/admin/support-requests/decision", {
      reference,
      decision: "verify",
      reason: "eligible_secondary_proof",
    });
    expect(decision.status).toBe(204);
    const verification = await protectedRequest(
      accessToken,
      `/v1/me/support-requests/${reference}/verification`,
    );
    expect(await verification.json()).toMatchObject({ status: "verified" });
    const legacy = await protectedRequest(accessToken, `/v1/me/support-requests/${reference}`);
    expect(await legacy.json()).toEqual({
      reference,
      status: "open",
      openedAt: expect.any(String),
      expiresAt: expect.any(String),
      closedAt: null,
    });
    expect((await profile(accessToken)).status).toBe(200);
    const preparation = await protectedRequest(accessToken, preparePath, {
      supportReference: reference,
    });
    expect(preparation.status).toBe(201);
    const { id, receipt } = (await preparation.json()) as { id: string; receipt: string };
    const approval = await protectedProof(
      accessToken,
      "support_deletion_confirm",
      "google",
      google,
      id,
    );
    const confirmed = await protectedRequest(accessToken, `${preparePath}/${id}/confirm`, {
      ...approval,
      approved: true,
    });
    expect(confirmed.status).toBe(202);
    expect((await profile(accessToken)).status).toBe(401);
    const status = await protectedRequest(receipt, `/v1/deletion-requests/${id}`);
    expect(status.status).toBe(200);
    expect(deletionStatusSchema.parse(await status.json()).status).not.toBe(
      "awaiting_confirmation",
    );
  });

  it("recovers one open deletion support request across concurrent proofs and cancels on unlink", async () => {
    const { apple, google, accessToken, secondary } = await accountWithSecondary();
    const cases = "/v1/me/support-requests";
    expect((await protectedRequest(accessToken, `${cases}/current`)).status).toBe(404);
    const proofs = await Promise.all(
      Array.from({ length: 2 }, () =>
        protectedProof(accessToken, "support_deletion_open", "google", google, secondary.id),
      ),
    );
    const submitted = await Promise.all(proofs.map((proof) => submitSupport(accessToken, proof)));
    expect(submitted.map(({ status }) => status).sort()).toEqual([200, 201]);
    const opened = await Promise.all(
      submitted.map(
        async (response) => (await response.json()) as { reference: string; status: string },
      ),
    );
    expect(opened[0]).toEqual(opened[1]);
    expect(opened[0]).toMatchObject({ reference: expect.any(String), status: "open" });
    const current = await protectedRequest(accessToken, `${cases}/current`);
    expect(await current.json()).toEqual(opened[0]);
    expect((await submitSupport(accessToken, proofs[0])).status).toBe(401);
    const racingProof = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const unlink = await protectedProof(accessToken, "unlink", "apple", apple, secondary.id);
    const [unlinked, racingOpen] = await Promise.all([
      protectedRequest(accessToken, `/v1/me/sign-in-methods/${secondary.id}/unlink`, {
        ...unlink,
        approved: true,
      }),
      submitSupport(accessToken, racingProof),
    ]);
    expect(unlinked.status).toBe(204);
    expect([200, 401]).toContain(racingOpen.status);
    expect((await submitSupport(accessToken, racingProof)).status).toBe(401);
    expect(
      await (await protectedRequest(accessToken, `${cases}/${opened[0].reference}`)).json(),
    ).toMatchObject({ status: "canceled" });
    expect((await protectedRequest(accessToken, `${cases}/current`)).status).toBe(404);
    expect((await profile(accessToken)).status).toBe(200);
  });

  it("binds a first support request to the exact secondary method through unlink and relink", async () => {
    const { apple, google, accessToken, secondary } = await accountWithSecondary();
    const first = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const unused = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const unlink = await protectedProof(accessToken, "unlink", "apple", apple, secondary.id);
    const [opened, unlinked] = await Promise.all([
      submitSupport(accessToken, first),
      protectedRequest(accessToken, `/v1/me/sign-in-methods/${secondary.id}/unlink`, {
        ...unlink,
        approved: true,
      }),
    ]);
    expect(unlinked.status).toBe(204);
    expect([201, 401]).toContain(opened.status);
    expect((await protectedRequest(accessToken, "/v1/me/support-requests/current")).status).toBe(
      404,
    );
    if (opened.ok) {
      const { reference } = (await opened.json()) as { reference: string };
      const status = await protectedRequest(accessToken, `/v1/me/support-requests/${reference}`);
      expect(await status.json()).toMatchObject({ status: "canceled" });
    }
    const relinked = await linkSecondary(accessToken, apple, google);
    expect(relinked.id).not.toBe(secondary.id);
    expect((await submitSupport(accessToken, unused)).status).toBe(401);
    const fresh = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      relinked.id,
    );
    expect((await submitSupport(accessToken, fresh)).status).toBe(201);
  });

  it("requires a separate staff session and commits a minimal audit before disclosing a case", async () => {
    const { google, accessToken, secondary } = await accountWithSecondary();
    const proof = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const opened = await submitSupport(accessToken, proof);
    expect(opened.status).toBe(201);
    const { reference } = (await opened.json()) as { reference: string };
    const handle = crypto.randomUUID();
    const attempt = await prepareStaff(handle);
    const db = app.get(Database);
    expect((await post("/v1/admin/auth/exchange", attempt)).status).toBe(401);
    const staff = await db.orm.public.StaffIdentity.create({ handle });
    const lookup = (token: string) =>
      protectedRequest(token, "/v1/admin/support-requests/lookup", {
        reference,
        purpose: "handle_deletion_support",
      });
    expect((await lookup(accessToken)).status).toBe(401);
    expect((await post("/v1/auth/exchange", attempt)).status).toBe(401);
    const token = await staffSignIn(attempt);
    expect((await post("/v1/admin/auth/exchange", attempt)).status).toBe(401);
    expect((await profile(token)).status).toBe(401);
    expect((await lookup(token)).status).toBe(403);
    await db.orm.public.StaffPermissionGrant.create({
      staffId: staff.id,
      permission: "read_support_case",
    });
    const result = await lookup(token);
    expect(result.status).toBe(200);
    expect(result.headers.get("cache-control")).toBe("no-store");
    expect(await result.json()).toEqual({
      provider: "google",
      status: "open",
      openedAt: expect.any(String),
      expiresAt: expect.any(String),
      closedAt: null,
    });
    const request = await db.orm.public.DeletionSupportRequest.where({ reference }).firstOrThrow();
    expect(await db.orm.public.StaffReadAudit.where({ staffId: staff.id }).all()).toEqual([
      {
        id: expect.any(String),
        staffId: staff.id,
        caseId: request.id,
        action: "read_support_case",
        purpose: "handle_deletion_support",
        outcome: "disclosed",
        occurredAt: expect.any(Date),
      },
    ]);
    await db.orm.public.StaffPermissionGrant.where({ staffId: staff.id }).deleteAll();
    expect((await lookup(token)).status).toBe(403);
    expect(
      (await protectedRequest(token, "/v1/admin/sessions/current", undefined, "DELETE")).status,
    ).toBe(204);
    expect((await lookup(token)).status).toBe(401);
    const expiring = await staffSignIn(await prepareStaff(staff.handle));
    seconds += 900;
    expect((await lookup(expiring)).status).toBe(401);
    const disabled = await staffSignIn(await prepareStaff(staff.handle));
    await db.orm.public.StaffIdentity.where({ id: staff.id }).updateFirst({
      disabledAt: new Date(start + seconds * 1_000),
    });
    expect((await lookup(disabled)).status).toBe(401);
    expect((await post("/v1/admin/auth/exchange", await prepareStaff(staff.handle))).status).toBe(
      401,
    );
    seconds += 30 * 24 * 60 * 60;
    await expect
      .poll(
        () =>
          db.orm.public.StaffReadAudit.where({ staffId: staff.id })
            .aggregate((a) => ({ total: a.count() }))
            .then((r) => r.total),
        { timeout: 3_000 },
      )
      .toBe(0);
    await expect
      .poll(() =>
        db.orm.public.DeletionSupportRequest.where({ reference })
          .aggregate((a) => ({ total: a.count() }))
          .then((r) => r.total),
      )
      .toBe(0);
  });

  it("withholds case details when the audit insert fails and when self-service deletion wins", async () => {
    const { apple, google, accessToken, secondary } = await accountWithSecondary();
    const proof = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const opened = await submitSupport(accessToken, proof);
    expect(opened.status).toBe(201);
    const { reference } = (await opened.json()) as { reference: string };
    const db = app.get(Database);
    const record = await db.orm.public.DeletionSupportRequest.where({ reference }).firstOrThrow();
    expect(record.originalUnavailableDeclaredAt).toEqual(record.openedAt);
    const staff = await createStaffWithPermissions(db, [{ permission: "read_support_case" }]);
    const token = await staffSignIn(await prepareStaff(staff.handle));
    const lookup = (credential = token) =>
      protectedRequest(credential, "/v1/admin/support-requests/lookup", {
        reference,
        purpose: "handle_deletion_support",
      });
    ok(databaseUrl);
    const schema = new URL(databaseUrl).searchParams.get("schema") ?? "public";
    ok(/^[A-Za-z0-9_]+$/.test(schema));
    ok(/^[0-9a-f-]{36}$/.test(record.id));
    const table = `"${schema}"."StaffReadAudit"`;
    await adminSql(
      databaseUrl,
      `ALTER TABLE ${table} ADD CONSTRAINT support_audit_test_guard CHECK ("caseId" <> '${record.id}'::uuid) NOT VALID`,
    );
    try {
      const refused = await lookup();
      expect(refused.status).toBe(503);
      expect(await refused.json()).toEqual({
        code: "UNAVAILABLE",
        message: "The service is unavailable.",
        requestId: expect.any(String),
      });
      expect(
        await db.orm.public.StaffReadAudit.where({ caseId: record.id })
          .aggregate((a) => ({ total: a.count() }))
          .then((r) => r.total),
      ).toBe(0);
    } finally {
      await adminSql(databaseUrl, `ALTER TABLE ${table} DROP CONSTRAINT support_audit_test_guard`);
    }
    const preparation = await protectedRequest(accessToken, "/v1/me/deletion-requests", {});
    const { id, receipt } = (await preparation.json()) as { id: string; receipt: string };
    expect((await lookup(receipt)).status).toBe(401);
    const approve = await protectedProof(accessToken, "deletion_confirm", "apple", apple, id);
    const release = Promise.withResolvers<void>();
    const held = Promise.withResolvers<void>();
    const holdAudit = db.client.transaction(async (tx) => {
      await tx.execute(
        tx.raw.sql`LOCK TABLE "public"."StaffReadAudit" IN SHARE MODE`.affectedCount().build(),
      );
      held.resolve();
      await release.promise;
    });
    const waitingForLock = async (pattern: string) => {
      const [wait] = await db.client.query(
        db.client.raw.sql`
          SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE pid <> pg_backend_pid()
          AND datname = current_database() AND wait_event_type = 'Lock' AND query LIKE ${pattern}) AS waiting
        `
          .returnsRow({ waiting: "pg/bool@1" })
          .build(),
      );
      return wait.waiting;
    };
    await Promise.race([held.promise, holdAudit]);
    const read = lookup();
    let confirm: Promise<Response> | undefined;
    try {
      await expect
        .poll(() => waitingForLock(`%INSERT INTO%${schema}%StaffReadAudit%`), {
          interval: 10,
          timeout: 800,
        })
        .toBe(true);
      confirm = protectedRequest(accessToken, `/v1/me/deletion-requests/${id}/confirm`, {
        ...approve,
        approved: true,
      });
      await expect
        .poll(() => waitingForLock(`%UPDATE%${schema}%AppAccount%`), { interval: 10, timeout: 800 })
        .toBe(true);
    } finally {
      release.resolve();
      await holdAudit;
      await Promise.allSettled([read, confirm]);
    }
    const [concurrentRead, confirmed] = await Promise.all([read, confirm]);
    ok(confirmed);
    expect(confirmed.status).toBe(202);
    expect(concurrentRead.status).toBe(200);
    expect((await lookup()).status).toBe(404);
    expect(
      (await protectedRequest(accessToken, `/v1/me/support-requests/${reference}`)).status,
    ).toBe(401);
    await expect
      .poll(() =>
        db.orm.public.DeletionSupportRequest.where({ reference })
          .aggregate((a) => ({ total: a.count() }))
          .then((r) => r.total),
      )
      .toBe(0);
    expect(
      await db.orm.public.StaffReadAudit.where({ caseId: record.id })
        .aggregate((a) => ({ total: a.count() }))
        .then((r) => r.total),
    ).toBe(1);
  });

  it("enforces case ownership, expiration and cancellation independently of retention cleanup", async () => {
    const { apple, google, accessToken, secondary } = await accountWithSecondary();
    const cases = "/v1/me/support-requests";
    const bogus = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      crypto.randomUUID(),
      secondary.id,
    );
    expect((await submitSupport(accessToken, bogus)).status).toBe(401);
    const proof = await protectedProof(
      accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    expect((await protectedRequest(accessToken, cases, { ...proof, approved: true })).status).toBe(
      400,
    );
    const opened = await submitSupport(accessToken, proof);
    expect(opened.status).toBe(201);
    const { reference, expiresAt } = (await opened.json()) as {
      reference: string;
      expiresAt: string;
    };
    const other = await exchange(await prepare("apple", "register", crypto.randomUUID()));
    expect((await protectedRequest(other.accessToken, `${cases}/${reference}`)).status).toBe(404);
    const day = 24 * 60 * 60;
    seconds += 7 * day;
    const renewed = await exchange(await prepare("apple", "sign_in", apple));
    expect((await protectedRequest(renewed.accessToken, `${cases}/current`)).status).toBe(404);
    const expired = await protectedRequest(renewed.accessToken, `${cases}/${reference}`);
    expect(await expired.json()).toMatchObject({ status: "expired", closedAt: expiresAt });
    const next = await protectedProof(
      renewed.accessToken,
      "support_deletion_open",
      "google",
      google,
      secondary.id,
    );
    const [second, staleCancel] = await Promise.all([
      submitSupport(renewed.accessToken, next),
      protectedRequest(renewed.accessToken, `${cases}/${reference}`, undefined, "DELETE"),
    ]);
    expect(second.status).toBe(201);
    expect(staleCancel.status).toBe(204);
    const replacement = (await second.json()) as { reference: string };
    expect(replacement.reference).not.toBe(reference);
    expect(
      (await protectedRequest(renewed.accessToken, `${cases}/${reference}`, undefined, "DELETE"))
        .status,
    ).toBe(204);
    expect(
      await (await protectedRequest(renewed.accessToken, `${cases}/current`)).json(),
    ).toMatchObject({ reference: replacement.reference });
    expect(
      (
        await protectedRequest(
          renewed.accessToken,
          `${cases}/${replacement.reference}`,
          undefined,
          "DELETE",
        )
      ).status,
    ).toBe(204);
    const canceled = await protectedRequest(
      renewed.accessToken,
      `${cases}/${replacement.reference}`,
    );
    expect(await canceled.json()).toMatchObject({ status: "canceled" });
    expect((await submitSupport(renewed.accessToken, next)).status).toBe(401);
    seconds += 7 * day;
    const fresh = await exchange(await prepare("apple", "sign_in", apple));
    expect((await protectedRequest(fresh.accessToken, `${cases}/${reference}`)).status).toBe(404);
    expect(
      (await protectedRequest(fresh.accessToken, `${cases}/${replacement.reference}`)).status,
    ).toBe(404);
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
    const environment = {
      API_ENV: "test",
      SYNTHETIC_PROOF_SECRET: proofSecret,
      SYNTHETIC_STAFF_PROOF_SECRET: staffSecret,
    };
    let instance: Awaited<ReturnType<typeof createApi>> | undefined;
    let restoreDatabase: Database | undefined;
    try {
      await adminSql(databaseUrl, 'CREATE DATABASE "' + name + '"');
      execFileSync(process.execPath, ["x", "--bun", "prisma", "db", "init", "--db", source.href], {
        cwd: new URL("..", import.meta.url),
        env: { ...process.env, DATABASE_URL: source.href },
        stdio: "pipe",
      });
      const sourceConfig = { ...environment, DATABASE_URL: source.href };
      instance = await createApi(sourceConfig);
      await instance.listen(0, "127.0.0.1");
      baseUrl = await instance.getUrl();
      const { apple: subject, google, accessToken, secondary } = await accountWithSecondary();
      const original = { accessToken };
      const originalId = await accountId(accessToken);
      const supportProof = await protectedProof(
        accessToken,
        "support_deletion_open",
        "google",
        google,
        secondary.id,
      );
      const opened = await submitSupport(accessToken, supportProof);
      expect(opened.status).toBe(201);
      const { reference } = (await opened.json()) as { reference: string };
      const staff = await createStaffWithPermissions(instance.get(Database), [
        { permission: "read_support_case" },
      ]);
      const staffToken = await staffSignIn(await prepareStaff(staff.handle));
      const lookup = () =>
        protectedRequest(staffToken, "/v1/admin/support-requests/lookup", {
          reference,
          purpose: "handle_deletion_support",
        });
      expect((await lookup()).status).toBe(200);
      const oldRegistration = await prepare("apple", "register", subject);
      const lateSubject = crypto.randomUUID();
      const lateRegistration = await prepare("apple", "register", lateSubject);
      await instance.close();
      instance = undefined;
      await adminSql(databaseUrl, 'CREATE DATABASE "' + restoredName + '" TEMPLATE "' + name + '"');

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
      expect((await lookup()).status).toBe(503);
      restoreDatabase = new Database(readConfiguration(recoveryConfig));
      await expect(reconcileDeletionEvidence(restoreDatabase, "{}", digest)).rejects.toThrow(
        "digest mismatch",
      );
      expect((await fetch(new URL("/ready", baseUrl))).status).toBe(503);
      await reconcileDeletionEvidence(restoreDatabase, evidence, digest);
      expect((await fetch(new URL("/ready", baseUrl))).status).toBe(200);
      expect((await profile(original.accessToken)).status).toBe(401);
      expect((await lookup()).status).toBe(404);
      expect((await post("/v1/auth/exchange", oldRegistration)).status).toBe(401);
      await expect
        .poll(
          async () =>
            deletionStatusSchema.parse(
              await (await protectedRequest(receipt, "/v1/deletion-requests/" + id)).json(),
            ).status,
        )
        .toBe("completed");
      expect(
        await restoreDatabase.orm.public.DeletionSupportRequest.where({ reference })
          .aggregate((a) => ({ total: a.count() }))
          .then((r) => r.total),
      ).toBe(0);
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
      await restoreDatabase?.client.close();
      await adminSql(databaseUrl, 'DROP DATABASE IF EXISTS "' + restoredName + '"');
      await adminSql(databaseUrl, 'DROP DATABASE IF EXISTS "' + name + '"');
      await admin.client.close();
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
    const issuedAt = Math.floor(start / 1_000) + seconds;
    const proof = await new SignJWT({ nonce, intent })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer(`urn:tallylane:synthetic:${provider}`)
      .setAudience("tallylane-api:local")
      .setSubject(subject)
      .setIssuedAt(issuedAt - 60)
      .setExpirationTime(issuedAt + 600)
      .sign(new TextEncoder().encode(proofSecret));
    return { challengeId, proof };
  }

  async function accountWithSecondary() {
    const apple = crypto.randomUUID();
    const google = crypto.randomUUID();
    const { accessToken } = await exchange(await prepare("apple", "register", apple));
    return {
      apple,
      google,
      accessToken,
      secondary: await linkSecondary(accessToken, apple, google),
    };
  }

  async function linkSecondary(accessToken: string, apple: string, google: string) {
    const links = "/v1/me/sign-in-links";
    const candidate = await protectedProof(accessToken, "link_candidate", "google", google);
    const staged = await protectedRequest(accessToken, links, candidate);
    expect(staged.status).toBe(201);
    const { id } = (await staged.json()) as { id: string };
    const approve = await protectedProof(accessToken, "link_confirm", "apple", apple, id);
    expect(
      (
        await protectedRequest(accessToken, `${links}/${id}/confirm`, {
          ...approve,
          approved: true,
        })
      ).status,
    ).toBe(200);
    const summary = profileSchema.parse(await (await profile(accessToken)).json());
    const secondary = summary.signInMethods.find((method) => !method.original);
    ok(secondary);
    return secondary;
  }

  function submitSupport(token: string, proof: { challengeId: string; proof: string }) {
    return protectedRequest(token, "/v1/me/support-requests", {
      ...proof,
      approved: true,
      originalUnavailable: true,
    });
  }

  async function prepareStaff(handle: string) {
    const response = await post("/v1/admin/auth/challenges", {});
    expect(response.status).toBe(201);
    const { challengeId, nonce } = challengeResponseSchema.parse(await response.json());
    const issuedAt = Math.floor(start / 1_000) + seconds - 1;
    const proof = await new SignJWT({ nonce })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer("urn:tallylane:synthetic:staff")
      .setAudience("tallylane-admin:local")
      .setSubject(handle)
      .setIssuedAt(issuedAt)
      .setExpirationTime(issuedAt + 120)
      .sign(new TextEncoder().encode(staffSecret));
    return { challengeId, proof };
  }

  async function staffSignIn(attempt: Awaited<ReturnType<typeof prepareStaff>>) {
    const response = await post("/v1/admin/auth/exchange", attempt);
    expect(response.status).toBe(200);
    const { accessToken } = (await response.json()) as { accessToken: string };
    return accessToken;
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
    await verifyCompiledRuntime(
      databaseUrl,
      proofSecret,
      staffSecret,
      async (compiledUrl, excludeFromLogs) => {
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
          const summary = profileSchema.parse(await (await profile(owner.accessToken)).json());
          const secondary = summary.signInMethods.find((method) => !method.original);
          ok(secondary);
          const supportProof = await protectedProof(
            owner.accessToken,
            "support_deletion_open",
            "google",
            google,
            secondary.id,
          );
          const opened = await submitSupport(owner.accessToken, supportProof);
          expect(opened.status).toBe(201);
          const { reference } = (await opened.json()) as { reference: string };
          const staff = await createStaffWithPermissions(app.get(Database), [
            { permission: "read_support_case" },
          ]);
          const staffToken = await staffSignIn(await prepareStaff(staff.handle));
          const lookup = () =>
            protectedRequest(staffToken, "/v1/admin/support-requests/lookup", {
              reference,
              purpose: "handle_deletion_support",
            });
          expect((await lookup()).status).toBe(200);
          const staffDb = app.get(Database);
          await staffDb.orm.public.StaffPermissionGrant.where({ staffId: staff.id }).deleteAll();
          expect((await lookup()).status).toBe(403);
          await staffDb.orm.public.StaffPermissionGrant.create({
            staffId: staff.id,
            permission: "read_support_case",
          });
          excludeFromLogs(reference, staffToken, supportProof.proof, staff.handle);
          const deletion = await protectedRequest(
            owner.accessToken,
            "/v1/me/deletion-requests",
            {},
          );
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
          expect((await lookup()).status).toBe(404);
        } finally {
          baseUrl = previous;
        }
      },
    );
  }, 15_000);
});
