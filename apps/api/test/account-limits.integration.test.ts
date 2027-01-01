import { SignJWT } from "jose";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import {
  accountDataFeedSchema,
  accountDataRecordListSchema,
  accountDataRecordSchema,
  apiErrorSchema,
  challengeResponseSchema,
  manualTransactionListSchema,
  profileSchema,
  sessionSchema,
} from "@tallylane/contracts";
import {
  ACCOUNT_ATTACHMENT_BYTE_LIMIT,
  ACCOUNT_MANUAL_TRANSACTION_LIMIT,
  ACCOUNT_RECORD_LIMIT,
} from "../src/account-data/limits.js";
import { createApi } from "../src/bootstrap.js";
import { Database } from "../src/database.js";

const databaseUrl = process.env.TEST_DATABASE_URL;
const secret = "synthetic-account-limits-secret-not-used-outside-tests";

describe.skipIf(!databaseUrl)("Account data paging and quotas", () => {
  let app: Awaited<ReturnType<typeof createApi>>;
  let baseUrl: string;

  beforeAll(async () => {
    app = await createApi({
      API_ENV: "test",
      DATABASE_URL: databaseUrl!,
      SYNTHETIC_PROOF_SECRET: secret,
    });
    await app.listen(0, "127.0.0.1");
    baseUrl = await app.getUrl();
  });

  afterAll(async () => app?.close());

  async function call(path: string, token?: string, method = "GET", body?: unknown) {
    return fetch(new URL(path, baseUrl), {
      method,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(body === undefined ? {} : { "Content-Type": "application/json" }),
        ...(method === "DELETE" ? { "X-Base-Revision": "1" } : {}),
      },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
  }

  async function register() {
    const challenge = challengeResponseSchema.parse(
      await (
        await call("/v1/auth/challenges", undefined, "POST", {
          provider: "google",
          intent: "register",
        })
      ).json(),
    );
    const now = Math.floor(Date.now() / 1_000);
    const proof = await new SignJWT({
      nonce: challenge.nonce,
      intent: "register",
      email: "limits@example.invalid",
    })
      .setProtectedHeader({ alg: "HS256" })
      .setIssuer("urn:tallylane:synthetic:google")
      .setAudience("tallylane-api:local")
      .setSubject(crypto.randomUUID())
      .setIssuedAt(now - 60)
      .setExpirationTime(now + 600)
      .sign(new TextEncoder().encode(secret));
    const session = sessionSchema.parse(
      await (
        await call("/v1/auth/exchange", undefined, "POST", {
          challengeId: challenge.challengeId,
          proof,
        })
      ).json(),
    );
    const { accountId } = profileSchema.parse(
      await (await call("/v1/me", session.accessToken)).json(),
    );
    return { token: session.accessToken, accountId };
  }

  async function create(token: string, payload: Record<string, string>) {
    const response = await call("/v1/me/account-data", token, "POST", { kind: "work", payload });
    expect(response.status).toBe(201);
    return accountDataRecordSchema.parse(await response.json());
  }

  async function list(token: string, query: string) {
    const response = await call(`/v1/me/account-data${query}`, token);
    expect(response.status).toBe(200);
    return accountDataRecordListSchema.parse(await response.json());
  }

  async function feed(token: string, query = "") {
    const response = await call(`/v1/me/account-data/changes${query}`, token);
    expect(response.status).toBe(200);
    return accountDataFeedSchema.parse(await response.json());
  }

  async function expectFull(response: Response) {
    expect(response.status).toBe(403);
    expect(apiErrorSchema.parse(await response.json()).code).toBe("QUOTA_EXCEEDED");
  }

  it("pages records by id until there are no more", async () => {
    const { token } = await register();
    const ids: string[] = [];
    for (const title of ["a", "b", "c"]) ids.push((await create(token, { title })).id);

    const first = await list(token, "?limit=2");
    expect(first.records).toHaveLength(2);
    const second = await list(token, `?limit=2&cursor=${first.next}`);
    expect(second.next).toBeNull();
    expect([...first.records, ...second.records].map((record) => record.id)).toEqual(ids.sort());
    expect((await list(token, "?kind=artifact")).records).toEqual([]);
    expect((await call("/v1/me/account-data?cursor=x", token)).status).toBe(400);
    expect((await call("/v1/me/account-data?limit=101", token)).status).toBe(400);
  });

  it("ends a page early when large records would make the response too big", async () => {
    const { token } = await register();
    const text = "a".repeat(900 * 1_024);
    for (let index = 0; index < 5; index += 1) await create(token, { text });

    const first = await list(token, "");
    expect(first.records).toHaveLength(3);
    expect((await list(token, `?cursor=${first.next}`)).records).toHaveLength(2);
    const changes = await feed(token);
    expect([changes.changes.length, changes.hasMore]).toEqual([3, true]);
    const rest = await feed(token, `?cursor=${changes.next}`);
    expect([rest.changes.length, rest.hasMore]).toEqual([2, false]);
  });

  it("keeps only the latest change of each record in the feed", async () => {
    const { token } = await register();
    const record = await create(token, { title: "first" });
    const path = `/v1/me/account-data/work/${record.id}`;
    const update = { baseRevision: 1, payload: { title: "second" } };
    expect((await call(path, token, "PUT", update)).status).toBe(200);

    const { changes } = await feed(token);
    expect(changes.map((change) => change.record.payload)).toEqual([{ title: "second" }]);
  });

  it("refuses new records past the count, and lets deletion make room", async () => {
    const { token, accountId } = await register();
    const record = await create(token, { title: "kept" });
    const { client } = app.get(Database);
    await client.query(
      client.raw.sql`
        INSERT INTO "public"."AccountRecord"
          (id, "accountId", kind, revision, payload, "createdAt", "updatedAt")
        SELECT gen_random_uuid(), ${accountId}::uuid, 'work', 1, '{}', now(), now()
        FROM generate_series(2, ${ACCOUNT_RECORD_LIMIT})
        RETURNING 1 AS one
      `
        .returnsRow({ one: "pg/int4@1" })
        .build(),
    );

    const body = { kind: "work", payload: {} };
    await expectFull(await call("/v1/me/account-data", token, "POST", body));
    const path = `/v1/me/account-data/work/${record.id}`;
    expect((await call(path, token, "DELETE")).status).toBe(204);
    expect((await call("/v1/me/account-data", token, "POST", body)).status).toBe(201);
  });

  it("refuses attachments past the byte limit but accepts a repeat of a stored one", async () => {
    const { token, accountId } = await register();
    const path = `/v1/me/attachments/${crypto.randomUUID()}`;
    const file = { contentsBase64: "AAAA" };
    expect((await call(path, token, "PUT", file)).status).toBe(204);
    const { client } = app.get(Database);
    await client.query(
      client.raw.sql`
        INSERT INTO "public"."AccountAttachment" (id, "accountId", "attachmentId", contents, "createdAt")
        VALUES (gen_random_uuid(), ${accountId}::uuid, gen_random_uuid(),
          repeat('A', ${ACCOUNT_ATTACHMENT_BYTE_LIMIT - 4}), now())
        RETURNING 1 AS one
      `
        .returnsRow({ one: "pg/int4@1" })
        .build(),
    );

    await expectFull(await call(`/v1/me/attachments/${crypto.randomUUID()}`, token, "PUT", file));
    expect((await call(path, token, "PUT", file)).status).toBe(204);
  });

  it("pages typed transactions and caps how many an account keeps", async () => {
    const { token, accountId } = await register();
    const { client } = app.get(Database);
    const entry = JSON.stringify({
      status: "draft",
      amountText: "",
      amountConvention: "vietnamese",
      currency: "VND",
      amountMinorUnits: null,
      direction: "unresolved",
      meaning: "unresolved",
      amountConfirmed: false,
      directionConfirmed: false,
      meaningConfirmed: false,
      categoryConfirmed: false,
      category: "",
      note: "",
      account: "",
      source: "",
      occurredAt: "2027-01-01T05:00:00.000Z",
      timeZone: "Asia/Ho_Chi_Minh",
      photoFingerprints: [],
      possibleDuplicateOf: [],
    });
    await client.query(
      client.raw.sql`
        INSERT INTO "public"."ManualTransaction"
          (id, "accountId", "transactionId", revision, entry, history, "createdAt", "updatedAt")
        SELECT gen_random_uuid(), ${accountId}::uuid, gen_random_uuid(), 1, ${entry}::jsonb, '[]',
          now(), now()
        FROM generate_series(1, ${ACCOUNT_MANUAL_TRANSACTION_LIMIT})
        RETURNING 1 AS one
      `
        .returnsRow({ one: "pg/int4@1" })
        .build(),
    );

    const raw = await (await call("/v1/me/manual-transactions?limit=2", token)).json();
    if (!("items" in (raw as object))) throw new Error(JSON.stringify(raw));
    const page = manualTransactionListSchema.parse(raw);
    expect(page.items).toHaveLength(2);
    expect(page.next).toBe(page.items[1]!.id);
    const following = manualTransactionListSchema.parse(
      await (await call(`/v1/me/manual-transactions?cursor=${page.next}`, token)).json(),
    );
    expect(following.items).toHaveLength(100);
    expect(following.items[0]!.id > page.next!).toBe(true);
    await expectFull(
      await call(`/v1/me/manual-transactions/${crypto.randomUUID()}`, token, "PUT", {
        baseRevision: 0,
        entry: JSON.parse(entry),
      }),
    );
  });
});
