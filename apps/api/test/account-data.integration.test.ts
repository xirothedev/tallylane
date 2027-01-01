import { SignJWT } from "jose";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import {
  accountDataFeedSchema,
  accountDataRecordListSchema,
  accountDataRecordSchema,
  bankHubStatusSchema,
  challengeResponseSchema,
  manualTransactionListSchema,
  manualTransactionSchema,
  profileSchema,
  sessionSchema,
} from "@tallylane/contracts";
import { createApi } from "../src/bootstrap.js";
import { Database } from "../src/database.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const proofSecret = "synthetic-account-data-integration-secret-not-used-outside-tests";

describe.skipIf(!databaseUrl)("Account data HTTP contract", () => {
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

  function jsonHeaders(token?: string, extra: Record<string, string> = {}) {
    return {
      "Content-Type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...extra,
    };
  }

  async function register() {
    const challengeResponse = await request("/v1/auth/challenges", {
      method: "POST",
      headers: jsonHeaders(),
      body: JSON.stringify({ provider: "google", intent: "register" }),
    });
    expect(challengeResponse.status).toBe(201);
    const { challengeId, nonce } = challengeResponseSchema.parse(await challengeResponse.json());
    const issuedAt = Math.floor(start / 1_000);
    const proof = await new SignJWT({
      nonce,
      intent: "register",
      email: "account-data@example.invalid",
    })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer("urn:tallylane:synthetic:google")
      .setAudience("tallylane-api:local")
      .setSubject(crypto.randomUUID())
      .setIssuedAt(issuedAt - 60)
      .setExpirationTime(issuedAt + 600)
      .sign(new TextEncoder().encode(proofSecret));
    const exchangeResponse = await request("/v1/auth/exchange", {
      method: "POST",
      headers: jsonHeaders(),
      body: JSON.stringify({ challengeId, proof }),
    });
    expect(exchangeResponse.status).toBe(200);
    const session = sessionSchema.parse(await exchangeResponse.json());
    const profileResponse = await request("/v1/me", {
      headers: { Authorization: `Bearer ${session.accessToken}` },
    });
    expect(profileResponse.status).toBe(200);
    const { accountId } = profileSchema.parse(await profileResponse.json());
    return { token: session.accessToken, accountId };
  }

  function auth(token: string, extra: Record<string, string> = {}) {
    return { Authorization: `Bearer ${token}`, ...extra };
  }

  it("stores an attachment once per account and removes it", async () => {
    const owner = await register();
    const other = await register();
    const path = `/v1/me/attachments/${crypto.randomUUID()}`;
    const put = (token: string, contentsBase64: string) =>
      request(path, {
        method: "PUT",
        headers: jsonHeaders(token),
        body: JSON.stringify({ contentsBase64 }),
      });
    // Larger than the default 16 KB body limit.
    const contents = Buffer.alloc(40_000, 7).toString("base64");
    expect((await put(owner.token, contents)).status).toBe(204);
    expect((await put(owner.token, contents)).status).toBe(204);
    expect((await put(owner.token, "b3RoZXI=")).status).toBe(409);
    expect((await request(path, { headers: auth(other.token) })).status).toBe(404);
    const read = await request(path, { headers: auth(owner.token) });
    expect(await read.json()).toMatchObject({ contentsBase64: contents });
    expect((await request(path, { method: "DELETE", headers: auth(owner.token) })).status).toBe(
      204,
    );
    expect((await request(path, { headers: auth(owner.token) })).status).toBe(404);
  });

  it("keeps manual transactions per account with revisions, drafts and full erasure", async () => {
    const owner = await register();
    const other = await register();
    const base = "/v1/me/manual-transactions";
    const entry = (overrides: Record<string, unknown> = {}) => ({
      status: "recorded",
      amountText: "45.000",
      amountConvention: "vietnamese",
      currency: "VND",
      amountMinorUnits: "45000",
      direction: "outflow",
      meaning: "expense",
      amountConfirmed: true,
      directionConfirmed: true,
      meaningConfirmed: true,
      categoryConfirmed: false,
      category: "",
      note: "Bữa trưa",
      account: "",
      source: "",
      occurredAt: "2027-01-01T05:00:00.000Z",
      timeZone: "Asia/Ho_Chi_Minh",
      photoFingerprints: [],
      possibleDuplicateOf: [],
      ...overrides,
    });
    const put = (id: string, body: unknown, token = owner.token) =>
      request(`${base}/${id}`, {
        method: "PUT",
        headers: jsonHeaders(token),
        body: JSON.stringify(body),
      });
    const list = async (token = owner.token) =>
      manualTransactionListSchema.parse(
        await (await request(base, { headers: auth(token) })).json(),
      ).items;
    const remove = (id: string, revision: number) =>
      request(`${base}/${id}`, {
        method: "DELETE",
        headers: auth(owner.token, { "X-Base-Revision": String(revision) }),
      });

    expect((await request(base)).status).toBe(401);
    const id = crypto.randomUUID();
    const draftId = crypto.randomUUID();

    // A recorded transaction must be complete; a draft may not be.
    const incomplete = { direction: "unresolved", amountMinorUnits: null };
    expect((await put(id, { baseRevision: 0, entry: entry(incomplete) })).status).toBe(400);
    const draft = { baseRevision: 0, entry: entry({ status: "draft", ...incomplete }) };
    expect((await put(draftId, draft)).status).toBe(200);

    const create = {
      baseRevision: 0,
      entry: entry(),
      completingDraft: { id: draftId, revision: 1 },
    };
    expect((await put(id, create)).status).toBe(200);
    // Retrying a write whose response was lost changes nothing.
    expect((await put(id, create)).status).toBe(200);
    expect((await list()).map((item) => [item.id, item.revision])).toEqual([[id, 1]]);
    expect(await list(other.token)).toEqual([]);
    expect((await put(id, { baseRevision: 1, entry: entry() }, other.token)).status).toBe(404);

    const edited = entry({ amountText: "50.000", amountMinorUnits: "50000" });
    const updated = manualTransactionSchema.parse(
      await (await put(id, { baseRevision: 1, entry: edited })).json(),
    );
    expect(updated.revision).toBe(2);
    expect(updated.history.map((item) => item.entry.amountMinorUnits)).toEqual(["45000"]);
    expect((await put(id, { baseRevision: 1, entry: entry({ note: "cũ" }) })).status).toBe(409);

    const second = crypto.randomUUID();
    const linked = entry({ possibleDuplicateOf: [id] });
    expect((await put(second, { baseRevision: 0, entry: linked })).status).toBe(200);
    expect((await remove(id, 1)).status).toBe(409);
    expect((await remove(id, 2)).status).toBe(204);
    expect((await remove(id, 2)).status).toBe(204);
    expect(
      (await list()).map((item) => [item.id, item.revision, item.entry.possibleDuplicateOf]),
    ).toEqual([[second, 2, []]]);
  });

  it("creates active records per account and kind, and exposes an incremental change feed", async () => {
    const owner = await register();
    const other = await register();

    expect((await request("/v1/me/account-data")).status).toBe(401);
    expect((await request("/v1/me/account-data/changes")).status).toBe(401);
    expect((await request("/v1/me/bank-hub/status")).status).toBe(401);

    const createdWork = await request("/v1/me/account-data", {
      method: "POST",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ kind: "work", payload: { title: "Rent", status: "todo" } }),
    });
    expect(createdWork.status).toBe(201);
    expect(createdWork.headers.get("cache-control")).toBe("no-store");
    const work = accountDataRecordSchema.parse(await createdWork.json());
    expect(work).toMatchObject({
      kind: "work",
      revision: 1,
      payload: { title: "Rent", status: "todo" },
      deletedAt: null,
    });

    const createdArtifact = await request("/v1/me/account-data", {
      method: "POST",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ kind: "artifact", payload: { documentId: "doc-1" } }),
    });
    expect(createdArtifact.status).toBe(201);
    const artifact = accountDataRecordSchema.parse(await createdArtifact.json());

    const list = await request("/v1/me/account-data?kind=work", {
      headers: auth(owner.token),
    });
    expect(list.status).toBe(200);
    expect(
      accountDataRecordListSchema.parse(await list.json()).records.map(({ id }) => id),
    ).toEqual([work.id]);
    expect(
      (
        await request("/v1/me/account-data", {
          headers: auth(other.token),
        })
      ).status,
    ).toBe(200);
    const otherList = accountDataRecordListSchema.parse(
      await (
        await request("/v1/me/account-data", {
          headers: auth(other.token),
        })
      ).json(),
    );
    expect(otherList.records).toEqual([]);
    expect(
      (await request(`/v1/me/account-data/work/${work.id}`, { headers: auth(other.token) })).status,
    ).toBe(404);

    const fetched = await request(`/v1/me/account-data/work/${work.id}`, {
      headers: auth(owner.token),
    });
    expect(fetched.status).toBe(200);
    expect(accountDataRecordSchema.parse(await fetched.json()).id).toBe(work.id);

    const firstPageResponse = await request("/v1/me/account-data/changes?limit=1", {
      headers: auth(owner.token),
    });
    expect(firstPageResponse.status).toBe(200);
    const firstPage = accountDataFeedSchema.parse(await firstPageResponse.json());
    expect(firstPage.changes).toHaveLength(1);
    expect(firstPage.next).not.toBeNull();
    expect(firstPage.changes[0]?.record.id).toBe(work.id);
    const nextPath = `/v1/me/account-data/changes?cursor=${firstPage.next}&limit=10`;
    const secondPageResponse = await request(nextPath, { headers: auth(owner.token) });
    const secondPage = accountDataFeedSchema.parse(await secondPageResponse.json());
    expect(secondPage.changes.map(({ record }) => record.id)).toEqual([artifact.id]);
    expect(secondPage.changes.every(({ record }) => record.revision === 1)).toBe(true);

    const filtered = await request("/v1/me/account-data/changes?kind=artifact", {
      headers: auth(owner.token),
    });
    const filteredFeed = accountDataFeedSchema.parse(await filtered.json());
    expect(filteredFeed.changes.map(({ record }) => record.id)).toEqual([artifact.id]);

    const otherFeed = await request("/v1/me/account-data/changes", {
      headers: auth(other.token),
    });
    const otherFeedPage = accountDataFeedSchema.parse(await otherFeed.json());
    expect(otherFeedPage).toEqual({ changes: [], next: null, hasMore: false });
    const emptyFeedWithCursor = await request("/v1/me/account-data/changes?cursor=0", {
      headers: auth(other.token),
    });
    expect(accountDataFeedSchema.parse(await emptyFeedWithCursor.json())).toEqual({
      changes: [],
      next: "0",
      hasMore: false,
    });

    const disabledHub = await request("/v1/me/bank-hub/status", {
      headers: auth(owner.token),
    });
    expect(disabledHub.status).toBe(200);
    expect(bankHubStatusSchema.parse(await disabledHub.json())).toEqual({
      enabled: false,
      provider: "bank_hub",
      mode: "incoming_only",
      verification: "unverified",
      reason: "disabled",
    });
  });

  it("uses optimistic revisions, rejects stale writes, and propagates tombstones", async () => {
    const owner = await register();
    const created = await request("/v1/me/account-data", {
      method: "POST",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ kind: "chat", payload: { title: "Thread" } }),
    });
    expect(created.status).toBe(201);
    const record = accountDataRecordSchema.parse(await created.json());

    const updatedResponse = await request(`/v1/me/account-data/chat/${record.id}`, {
      method: "PUT",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ baseRevision: 1, payload: { title: "Renamed" } }),
    });
    expect(updatedResponse.status).toBe(200);
    const updated = accountDataRecordSchema.parse(await updatedResponse.json());
    expect(updated).toMatchObject({ revision: 2, payload: { title: "Renamed" } });

    const staleResponse = await request(`/v1/me/account-data/chat/${record.id}`, {
      method: "PUT",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ baseRevision: 1, payload: { title: "Stale" } }),
    });
    expect(staleResponse.status).toBe(409);

    const missingHeader = await request(`/v1/me/account-data/chat/${record.id}`, {
      method: "DELETE",
      headers: auth(owner.token),
    });
    expect(missingHeader.status).toBe(400);

    const staleDelete = await request(`/v1/me/account-data/chat/${record.id}`, {
      method: "DELETE",
      headers: auth(owner.token, { "X-Base-Revision": "1" }),
    });
    expect(staleDelete.status).toBe(409);

    const deleted = await request(`/v1/me/account-data/chat/${record.id}`, {
      method: "DELETE",
      headers: auth(owner.token, { "X-Base-Revision": "2" }),
    });
    expect(deleted.status).toBe(204);
    expect(await deleted.text()).toBe("");
    expect(
      (
        await request(`/v1/me/account-data/chat/${record.id}`, {
          headers: auth(owner.token),
        })
      ).status,
    ).toBe(404);
    expect(
      (
        await request(`/v1/me/account-data/chat/${record.id}`, {
          method: "PUT",
          headers: jsonHeaders(owner.token),
          body: JSON.stringify({ baseRevision: 2, payload: { title: "After delete" } }),
        })
      ).status,
    ).toBe(404);
    expect(
      (
        await request(`/v1/me/account-data/chat/${record.id}`, {
          method: "DELETE",
          headers: auth(owner.token, { "X-Base-Revision": "999" }),
        })
      ).status,
    ).toBe(204);

    const feedResponse = await request("/v1/me/account-data/changes", {
      headers: auth(owner.token),
    });
    const feed = accountDataFeedSchema.parse(await feedResponse.json());
    // Earlier versions are gone, and deleted content with them.
    expect(feed.changes.map(({ record }) => record.revision)).toEqual([3]);
    expect(feed.changes.at(-1)).toMatchObject({
      record: { id: record.id, payload: {}, deletedAt: expect.any(String) },
    });
    const stored = await app
      .get(Database)
      .orm.public.AccountRecord.where({ id: record.id })
      .first();
    expect(stored?.payload).toEqual({});
    const listAfterDelete = await request("/v1/me/account-data?kind=chat", {
      headers: auth(owner.token),
    });
    expect(accountDataRecordListSchema.parse(await listAfterDelete.json()).records).toEqual([]);

    expect(
      (
        await request("/v1/me/account-data", {
          method: "POST",
          headers: jsonHeaders(owner.token),
          body: JSON.stringify({ kind: "not-a-kind", payload: {} }),
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await request("/v1/me/account-data?unknown=1", {
          headers: auth(owner.token),
        })
      ).status,
    ).toBe(400);
  });

  it("accepts large records, bounds them, and refuses text it cannot store", async () => {
    const owner = await register();
    const create = (payload: object) =>
      request("/v1/me/account-data", {
        method: "POST",
        headers: jsonHeaders(owner.token),
        body: JSON.stringify({ kind: "artifact", payload }),
      });
    const kept = accountDataRecordSchema.parse(await (await create({ title: "Kept" })).json());
    const large = await create({ body: "x".repeat(100_000) });
    expect(large.status).toBe(201);
    const { id } = accountDataRecordSchema.parse(await large.json());
    expect((await create({ body: "x".repeat(1_100_000) })).status).toBe(413);
    for (const payload of [{ a: "\0" }, { "\0": 1 }, { a: ["\u{d800}"] }]) {
      expect((await create(payload)).status).toBe(400);
    }

    await request(`/v1/me/account-data/artifact/${id}`, {
      method: "DELETE",
      headers: auth(owner.token, { "X-Base-Revision": "1" }),
    });
    const feed = accountDataFeedSchema.parse(
      await (await request("/v1/me/account-data/changes", { headers: auth(owner.token) })).json(),
    );
    expect(feed.changes.find(({ record }) => record.id === kept.id)?.record.payload).toEqual({
      title: "Kept",
    });
  });

  it("cascades account deletion to account-data records and changes", async () => {
    const owner = await register();
    const created = await request("/v1/me/account-data", {
      method: "POST",
      headers: jsonHeaders(owner.token),
      body: JSON.stringify({ kind: "memory", payload: { note: "Cascade me" } }),
    });
    expect(created.status).toBe(201);
    const database = app.get(Database);
    expect(
      await database.orm.public.AccountRecord.where({ accountId: owner.accountId }).all(),
    ).toHaveLength(1);
    expect(
      await database.orm.public.AccountDataChange.where({ accountId: owner.accountId }).all(),
    ).toHaveLength(1);

    await database.orm.public.AppAccount.where({ id: owner.accountId }).deleteAll();

    expect(
      await database.orm.public.AccountRecord.where({ accountId: owner.accountId }).all(),
    ).toEqual([]);
    expect(
      await database.orm.public.AccountDataChange.where({ accountId: owner.accountId }).all(),
    ).toEqual([]);
  });
});
