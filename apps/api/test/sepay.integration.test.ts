import { SignJWT } from "jose";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import {
  apiErrorSchema,
  challengeResponseSchema,
  profileSchema,
  sepayConnectionCredentialsSchema,
  sepayConnectionListSchema,
  sepayWebhookResponseSchema,
  sessionSchema,
  transactionSchema,
  transactionsFeedSchema,
  type SepayWebhookPayload,
} from "@tallylane/contracts";
import { createApi } from "../src/bootstrap.js";
import { Database } from "../src/database.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const proofSecret = "synthetic-sepay-integration-secret-not-used-outside-tests";

describe.skipIf(!databaseUrl)("SePay ingest HTTP contract", () => {
  let app: Awaited<ReturnType<typeof createApi>>;
  let baseUrl: string;
  let start: number;

  beforeEach(async () => {
    start = Date.now();
    app = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl!,
      SYNTHETIC_PROOF_SECRET: proofSecret,
    });
    await app.listen(0, "127.0.0.1");
    baseUrl = await app.getUrl();
  });

  afterEach(async () => app?.close());

  function request(path: string, init?: RequestInit) {
    return fetch(new URL(path, baseUrl), init);
  }

  function postJson(path: string, body: object, token?: string) {
    return request(path, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify(body),
    });
  }

  async function register() {
    const challengeResponse = await postJson("/v1/auth/challenges", {
      provider: "google",
      intent: "register",
    });
    expect(challengeResponse.status).toBe(201);
    const { challengeId, nonce } = challengeResponseSchema.parse(await challengeResponse.json());
    const issuedAt = Math.floor(start / 1_000);
    const proof = await new SignJWT({ nonce, intent: "register", email: "sepay@example.invalid" })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer("urn:tallylane:synthetic:google")
      .setAudience("tallylane-api:local")
      .setSubject(crypto.randomUUID())
      .setIssuedAt(issuedAt - 60)
      .setExpirationTime(issuedAt + 600)
      .sign(new TextEncoder().encode(proofSecret));
    const exchangeResponse = await postJson("/v1/auth/exchange", { challengeId, proof });
    expect(exchangeResponse.status).toBe(200);
    const session = sessionSchema.parse(await exchangeResponse.json());
    const profileResponse = await request("/v1/me", {
      headers: { Authorization: `Bearer ${session.accessToken}` },
    });
    expect(profileResponse.status).toBe(200);
    const { accountId } = profileSchema.parse(await profileResponse.json());
    return { token: session.accessToken, accountId };
  }

  async function createConnection(token: string, label?: string) {
    const response = await postJson("/v1/me/sepay/connections", label ? { label } : {}, token);
    expect(response.status).toBe(201);
    expect(response.headers.get("cache-control")).toBe("no-store");
    return sepayConnectionCredentialsSchema.parse(await response.json());
  }

  async function listConnections(token: string) {
    const response = await request("/v1/me/sepay/connections", {
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(response.status).toBe(200);
    return sepayConnectionListSchema.parse(await response.json());
  }

  function webhookToken(webhookUrl: string) {
    const token = new URL(webhookUrl).pathname.split("/").pop();
    if (!token) throw new Error("Missing webhook token");
    return token;
  }

  function sendWebhook(
    webhookUrl: string,
    apiKey: string | undefined,
    payload: unknown,
    contentType = "application/json",
  ) {
    return fetch(webhookUrl, {
      method: "POST",
      headers: {
        "Content-Type": contentType,
        ...(apiKey ? { Authorization: `Apikey ${apiKey}` } : {}),
      },
      body: JSON.stringify(payload),
    });
  }

  function payload(id: number, overrides: Partial<SepayWebhookPayload> = {}): SepayWebhookPayload {
    return {
      id,
      gateway: "MBBank",
      transactionDate: "2026-12-08 09:35:19",
      accountNumber: "0123456789",
      subAccount: null,
      code: null,
      content: "chuyen tien",
      transferType: "out",
      description: "MB",
      transferAmount: 5000,
      accumulated: 5517,
      referenceCode: "FT25174066530517",
      ...overrides,
    };
  }

  async function readFeed(token: string, query = "") {
    const response = await request(`/v1/me/transactions${query}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("no-store");
    return transactionsFeedSchema.parse(await response.json());
  }

  it("keeps connection credentials secret and account-scoped across rotate and revoke", async () => {
    const owner = await register();
    const other = await register();
    const noAuthList = await request("/v1/me/sepay/connections");
    expect(noAuthList.status).toBe(401);
    expect((await postJson("/v1/me/sepay/connections", {})).status).toBe(401);
    expect((await request("/v1/me/transactions")).status).toBe(401);

    const created = await createConnection(owner.token, "MB Bank primary");
    expect(created.connection).toMatchObject({
      label: "MB Bank primary",
      status: "active",
      rotatedAt: null,
      revokedAt: null,
      lastWebhookAt: null,
    });
    expect(created.apiKey).toMatch(/^sepay_[A-Za-z0-9_-]{43}$/);
    expect(webhookToken(created.webhookUrl)).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(created.webhookUrl).toBe(
      new URL(`/v1/webhooks/sepay/${webhookToken(created.webhookUrl)}`, baseUrl).toString(),
    );

    const ownerList = await listConnections(owner.token);
    expect(ownerList.connections).toHaveLength(1);
    expect(ownerList.connections[0]).not.toHaveProperty("webhookUrl");
    expect(ownerList.connections[0]).not.toHaveProperty("apiKey");
    expect((await listConnections(other.token)).connections).toEqual([]);

    const otherDelete = await request(`/v1/me/sepay/connections/${created.connection.id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${other.token}` },
    });
    expect(otherDelete.status).toBe(404);
    expect(
      (await postJson(`/v1/me/sepay/connections/${created.connection.id}/rotate`, {}, other.token))
        .status,
    ).toBe(404);

    expect((await sendWebhook(created.webhookUrl, undefined, payload(1))).status).toBe(401);
    expect((await sendWebhook(created.webhookUrl, "sepay_wrong", payload(1))).status).toBe(401);
    expect(
      (await sendWebhook(created.webhookUrl, created.apiKey, payload(1), "text/plain")).status,
    ).toBe(415);
    expect(
      (await sendWebhook(created.webhookUrl, created.apiKey, { gateway: "MBBank" })).status,
    ).toBe(400);

    const rotatedResponse = await postJson(
      `/v1/me/sepay/connections/${created.connection.id}/rotate`,
      {},
      owner.token,
    );
    expect(rotatedResponse.status).toBe(200);
    const rotated = sepayConnectionCredentialsSchema.parse(await rotatedResponse.json());
    expect(rotated.connection.id).toBe(created.connection.id);
    expect(rotated.connection.rotatedAt).not.toBeNull();
    expect(rotated.apiKey).not.toBe(created.apiKey);
    expect(webhookToken(rotated.webhookUrl)).not.toBe(webhookToken(created.webhookUrl));

    expect((await sendWebhook(created.webhookUrl, created.apiKey, payload(1))).status).toBe(401);
    expect((await sendWebhook(rotated.webhookUrl, created.apiKey, payload(1))).status).toBe(401);
    expect((await sendWebhook(created.webhookUrl, rotated.apiKey, payload(1))).status).toBe(401);
    const accepted = await sendWebhook(rotated.webhookUrl, rotated.apiKey, payload(1));
    expect(accepted.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await accepted.json())).toMatchObject({
      success: true,
      duplicate: false,
      possible: false,
    });

    const revoked = await request(`/v1/me/sepay/connections/${created.connection.id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${owner.token}` },
    });
    expect(revoked.status).toBe(204);
    expect(await revoked.text()).toBe("");
    expect((await listConnections(owner.token)).connections[0]).toMatchObject({
      id: created.connection.id,
      status: "revoked",
      revokedAt: expect.any(String),
    });
    expect(
      (await postJson(`/v1/me/sepay/connections/${created.connection.id}/rotate`, {}, owner.token))
        .status,
    ).toBe(409);
    const secondRevoke = await request(`/v1/me/sepay/connections/${created.connection.id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${owner.token}` },
    });
    expect(secondRevoke.status).toBe(204);
    expect((await sendWebhook(rotated.webhookUrl, rotated.apiKey, payload(2))).status).toBe(401);

    const feed = await readFeed(owner.token);
    expect(feed.items).toHaveLength(1);
    expect(feed.items[0]?.providerTransactionId).toBe("1");
  });

  it("ingests idempotently, flags review-only duplicates, and keeps evidence", async () => {
    const owner = await register();
    const other = await register();
    const connection = await createConnection(owner.token);
    const send = (body: SepayWebhookPayload) =>
      sendWebhook(connection.webhookUrl, connection.apiKey, body);
    const database = app.get(Database);

    const first = await send(payload(92704));
    expect(first.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await first.json())).toEqual({
      success: true,
      duplicate: false,
      possible: false,
    });
    const feedAfterFirst = await readFeed(owner.token);
    expect(feedAfterFirst.items).toHaveLength(1);
    const canonical = feedAfterFirst.items[0]!;
    expect(canonical).toMatchObject({
      provider: "sepay",
      providerTransactionId: "92704",
      bankCode: "MB",
      accountNumber: "0123456789",
      referenceCode: "FT25174066530517",
      direction: "out",
      amountMinorUnits: "5000",
      accumulatedMinorUnits: "5517",
      currency: "VND",
      possibleDuplicate: false,
      possibleDuplicateOfId: null,
    });
    expect((await readFeed(other.token)).items).toEqual([]);

    const evidenceAfterFirst = await database.orm.public.TransactionEvidence.where({
      transactionId: canonical.id,
    }).all();
    expect(evidenceAfterFirst).toHaveLength(1);
    expect(evidenceAfterFirst[0]).toMatchObject({
      matchReason: "primary",
      provider: "sepay",
      providerTransactionId: "92704",
      connectionId: connection.connection.id,
    });

    const providerReplay = await send(payload(92704, { content: "replayed" }));
    expect(providerReplay.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await providerReplay.json())).toMatchObject({
      success: true,
      duplicate: true,
      possible: false,
      reason: "provider_transaction_id",
    });

    const bankReferenceDuplicate = await send(
      payload(92705, {
        gateway: "MB Bank",
        referenceCode: " ft25174066530517 ",
        transferAmount: "5000",
      }),
    );
    expect(bankReferenceDuplicate.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await bankReferenceDuplicate.json())).toEqual({
      success: true,
      duplicate: true,
      possible: false,
      reason: "bank_reference",
    });
    expect((await readFeed(owner.token)).items).toHaveLength(1);
    const evidenceAfterDuplicate = await database.orm.public.TransactionEvidence.where({
      transactionId: canonical.id,
    }).all();
    expect(evidenceAfterDuplicate).toHaveLength(2);
    expect(evidenceAfterDuplicate.map((row) => row.matchReason).sort()).toEqual([
      "bank_reference_duplicate",
      "primary",
    ]);
    expect(
      evidenceAfterDuplicate.find((row) => row.providerTransactionId === "92705"),
    ).toMatchObject({ rawPayload: expect.objectContaining({ id: 92705 }) });

    const linkedReplay = await send(payload(92705, { content: "replayed link" }));
    expect(linkedReplay.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await linkedReplay.json())).toEqual({
      success: true,
      duplicate: true,
      possible: false,
      reason: "provider_transaction_id",
    });
    expect(
      await database.orm.public.TransactionEvidence.where({
        transactionId: canonical.id,
      }).all(),
    ).toHaveLength(2);

    const possibleReference = await send(
      payload(92706, { referenceCode: "FT25174066530517", transferAmount: 6000 }),
    );
    expect(possibleReference.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await possibleReference.json())).toEqual({
      success: true,
      duplicate: false,
      possible: true,
      reason: "bank_reference_context",
    });
    const feedAfterPossible = await readFeed(owner.token);
    expect(feedAfterPossible.items).toHaveLength(2);
    expect(feedAfterPossible.items[0]).toMatchObject({
      providerTransactionId: "92706",
      amountMinorUnits: "6000",
      possibleDuplicate: true,
      possibleDuplicateOfId: canonical.id,
    });
    expect(feedAfterPossible.items[1]?.id).toBe(canonical.id);

    const firstUnreferenced = await send(
      payload(92707, {
        gateway: "ACB",
        accountNumber: "999999",
        referenceCode: null,
        transferType: "in",
        transferAmount: 7000,
        transactionDate: "2026-12-08 10:00:00",
      }),
    );
    expect(firstUnreferenced.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await firstUnreferenced.json()).possible).toBe(false);
    const possibleAmountTime = await send(
      payload(92708, {
        gateway: "ACB",
        accountNumber: "999999",
        referenceCode: null,
        transferType: "in",
        transferAmount: "007000",
        transactionDate: "2026-12-08 10:05:00",
      }),
    );
    expect(possibleAmountTime.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await possibleAmountTime.json())).toMatchObject({
      success: true,
      duplicate: false,
      possible: true,
      reason: "amount_time_account",
    });
  });

  it("preserves provider identity and links SePay evidence to a cross-source bank reference", async () => {
    const owner = await register();
    const connection = await createConnection(owner.token);
    const database = app.get(Database);
    const shortcutsTransaction = await database.orm.public.LedgerTransaction.create({
      accountId: owner.accountId,
      provider: "shortcuts",
      providerTransactionId: "shortcut-1",
      bankCode: "MB",
      accountNumber: "0123456789",
      referenceCode: "FT25174066530518",
      direction: "out",
      amountMinorUnits: 5000n,
      currency: "VND",
      occurredAt: "2026-12-08 09:35:19",
      bankReferenceKey: "MB:0123456789:out:5000:VND:FT25174066530518",
      receivedAt: new Date(start),
    });
    const send = (body: SepayWebhookPayload) =>
      sendWebhook(connection.webhookUrl, connection.apiKey, body);

    const linked = await send(payload(93001, { referenceCode: "FT25174066530518" }));
    expect(linked.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await linked.json())).toEqual({
      success: true,
      duplicate: true,
      possible: false,
      reason: "bank_reference",
    });
    const feed = await readFeed(owner.token);
    expect(feed.items).toHaveLength(1);
    expect(feed.items[0]).toMatchObject({
      id: shortcutsTransaction.id,
      provider: "shortcuts",
      providerTransactionId: "shortcut-1",
    });

    const replay = await send(payload(93001, { referenceCode: "FT25174066530518" }));
    expect(replay.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await replay.json())).toEqual({
      success: true,
      duplicate: true,
      possible: false,
      reason: "provider_transaction_id",
    });
    const evidence = await database.orm.public.TransactionEvidence.where({
      transactionId: shortcutsTransaction.id,
    }).all();
    expect(evidence).toHaveLength(1);
    expect(evidence[0]).toMatchObject({
      provider: "sepay",
      providerTransactionId: "93001",
      matchReason: "bank_reference_duplicate",
    });
  });

  it("finds older reference-context candidates when many same-amount transactions exist", async () => {
    const owner = await register();
    const connection = await createConnection(owner.token);
    const database = app.get(Database);
    const older = await database.orm.public.LedgerTransaction.create({
      accountId: owner.accountId,
      provider: "sepay",
      providerTransactionId: "older-1",
      bankCode: "MB",
      accountNumber: "111111",
      referenceCode: "FTOLD",
      direction: "out",
      amountMinorUnits: 5000n,
      currency: "VND",
      occurredAt: "2026-12-08 09:35:19",
      receivedAt: new Date(start),
    });
    for (let index = 0; index < 25; index++) {
      await database.orm.public.LedgerTransaction.create({
        accountId: owner.accountId,
        provider: "sepay",
        providerTransactionId: `newer-${index}`,
        bankCode: "MB",
        accountNumber: "0123456789",
        referenceCode: `FTNEW${index}`,
        direction: "out",
        amountMinorUnits: 5000n,
        currency: "VND",
        occurredAt: "2026-12-08 09:35:19",
        receivedAt: new Date(start),
      });
    }

    const response = await sendWebhook(
      connection.webhookUrl,
      connection.apiKey,
      payload(94000, { referenceCode: "FTOLD" }),
    );
    expect(response.status).toBe(200);
    expect(sepayWebhookResponseSchema.parse(await response.json())).toEqual({
      success: true,
      duplicate: false,
      possible: true,
      reason: "bank_reference_context",
    });
    const feed = await readFeed(owner.token);
    const created = feed.items.find((item) => item.providerTransactionId === "94000");
    expect(created).toMatchObject({
      possibleDuplicate: true,
      possibleDuplicateOfId: older.id,
    });
  });

  it("records only the owner's explicit review, with history and account scope", async () => {
    const owner = await register();
    const other = await register();
    const connection = await createConnection(owner.token);
    for (const [id, transferType] of [
      [501, "out"],
      [502, "in"],
    ] as const) {
      const sent = await sendWebhook(
        connection.webhookUrl,
        connection.apiKey,
        payload(id, { transferType, referenceCode: `FT${id}${crypto.randomUUID()}` }),
      );
      expect(sent.status).toBe(200);
    }
    const feed = async () => {
      const response = await request("/v1/me/transactions", {
        headers: { Authorization: `Bearer ${owner.token}` },
      });
      return transactionsFeedSchema.parse(await response.json()).items;
    };
    const put = (id: string, body: object, token = owner.token) =>
      request(`/v1/me/transactions/${id}/review`, {
        method: "PUT",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
        body: JSON.stringify(body),
      });

    const items = await feed();
    expect(items.map((item) => item.review)).toEqual([null, null]);
    const outflow = items.find((item) => item.direction === "out")!;

    const expense = { decision: "expense", baseRevision: 0 };
    expect((await put(outflow.id, expense, other.token)).status).toBe(404);
    expect((await put(outflow.id, { decision: "income", baseRevision: 0 })).status).toBe(400);
    expect((await put(outflow.id, { decision: "duplicate", baseRevision: 0 })).status).toBe(400);

    const confirmed = await put(outflow.id, expense);
    expect(confirmed.status).toBe(200);
    expect(transactionSchema.parse(await confirmed.json()).review?.revision).toBe(1);
    const repeated = await put(outflow.id, expense);
    expect(repeated.status).toBe(200);
    expect(repeated.headers.get("x-ratelimit-limit")).toBe("300");
    expect(transactionSchema.parse(await repeated.json()).review?.revision).toBe(1);
    expect((await put(outflow.id, { decision: "internal_transfer", baseRevision: 0 })).status).toBe(
      409,
    );
    expect((await put(outflow.id, { decision: null, baseRevision: 1 })).status).toBe(200);

    const reviewed = (await feed()).find((item) => item.id === outflow.id)!;
    expect(reviewed.review).toMatchObject({ decision: null, revision: 2 });
    expect((await put(outflow.id, expense)).status).toBe(409);
  });

  it("keeps both legs of a transfer that share a bank reference unflagged", async () => {
    const owner = await register();
    const connection = await createConnection(owner.token);
    for (const [id, transferType, accountNumber] of [
      [601, "out", "0123456789"],
      [602, "in", "9876543210"],
    ] as const) {
      const sent = await sendWebhook(
        connection.webhookUrl,
        connection.apiKey,
        payload(id, { transferType, accountNumber }),
      );
      expect(sepayWebhookResponseSchema.parse(await sent.json())).toMatchObject({
        duplicate: false,
        possible: false,
      });
    }
  });

  it("stores a long webhook, cleans unstorable text, and records the delivery time", async () => {
    const owner = await register();
    const connection = await createConnection(owner.token);
    const sent = await sendWebhook(
      connection.webhookUrl,
      connection.apiKey,
      payload(701, {
        content: "mua\0 sách",
        description: "đ".repeat(8_192),
        "extra\0": "\u{d800}",
      } as Partial<SepayWebhookPayload>),
    );
    expect(sent.status).toBe(200);
    expect((await readFeed(owner.token)).items[0]?.content).toBe("mua sách");
    expect((await listConnections(owner.token)).connections[0]?.lastWebhookAt).not.toBeNull();
  });

  it("paginates the scoped feed with a bounded cursor and validates query parameters", async () => {
    const owner = await register();
    const connection = await createConnection(owner.token);
    for (const [index, amount] of [100, 200, 300].entries()) {
      const response = await sendWebhook(
        connection.webhookUrl,
        connection.apiKey,
        payload(1000 + index, {
          referenceCode: `FT${index}`,
          transferAmount: amount,
        }),
      );
      expect(response.status).toBe(200);
      await response.body?.cancel();
    }

    const headers = { Authorization: `Bearer ${owner.token}` };
    const limited = await request("/v1/me/transactions", { headers });
    expect(limited.headers.get("x-ratelimit-limit")).toBe("300");
    await limited.body?.cancel();
    const firstPage = await readFeed(owner.token, "?limit=2");
    expect(firstPage.items.map((item) => item.amountMinorUnits)).toEqual(["300", "200"]);
    expect(firstPage.next).toMatch(/^[1-9][0-9]*$/);
    const secondPage = await readFeed(owner.token, `?limit=2&cursor=${firstPage.next}`);
    expect(secondPage.items.map((item) => item.amountMinorUnits)).toEqual(["100"]);
    expect(secondPage.next).toBeNull();

    for (const query of [
      "?cursor=not-a-cursor",
      "?cursor=9999999999999999999",
      "?limit=0",
      "?limit=101",
      "?unexpected=1",
    ]) {
      const response = await request(`/v1/me/transactions${query}`, {
        headers: { Authorization: `Bearer ${owner.token}` },
      });
      expect(response.status, query).toBe(400);
      expect(apiErrorSchema.parse(await response.json()).code).toBe("INVALID_REQUEST");
    }
  });
});
