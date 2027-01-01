import { Inject, Injectable } from "@nestjs/common";
import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import {
  accountDataChangeSchema,
  accountDataRecordSchema,
  type AccountDataCreate,
  type AccountDataFeed,
  type AccountDataFeedQuery,
  type AccountDataListQuery,
  type AccountDataPayload,
  type AccountDataRecord,
  type AccountDataType,
  type AccountDataUpdate,
} from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import type { Contract, Models } from "../prisma/contract.d.js";
import { lockAccount } from "./account-lock.js";
import {
  ACCOUNT_RECORD_BYTE_LIMIT,
  ACCOUNT_RECORD_LIMIT,
  DEFAULT_PAGE_SIZE,
  cutPage,
} from "./limits.js";

type AccountRecordRow = Scalars<Models.public_AccountRecord>;
type AccountDataChangeRow = Scalars<Models.public_AccountDataChange>;

function toJsonValue(payload: AccountDataPayload): JsonValue {
  return JSON.parse(JSON.stringify(payload)) as JsonValue;
}

function toApiRecordFields(fields: {
  id: string;
  kind: AccountDataType;
  revision: number;
  payload: unknown;
  createdAt: Date;
  updatedAt: Date;
  deletedAt: Date | null;
}): AccountDataRecord {
  return accountDataRecordSchema.parse({
    id: fields.id,
    kind: fields.kind,
    revision: fields.revision,
    payload: fields.payload,
    createdAt: fields.createdAt.toISOString(),
    updatedAt: fields.updatedAt.toISOString(),
    deletedAt: fields.deletedAt?.toISOString() ?? null,
  });
}

function toApiRecord(row: AccountRecordRow): AccountDataRecord {
  return toApiRecordFields(row);
}

function toApiChange(row: AccountDataChangeRow) {
  return accountDataChangeSchema.parse({
    seq: row.seq.toString(),
    record: toApiRecordFields({
      id: row.recordId,
      kind: row.kind,
      revision: row.revision,
      payload: row.payload,
      createdAt: row.createdAt,
      updatedAt: row.changedAt,
      deletedAt: row.deletedAt,
    }),
  });
}

async function appendChange(
  tx: PostgresTransactionContext<Contract>,
  input: {
    accountId: SessionPrincipal["accountId"];
    recordId: string;
    kind: AccountDataType;
    revision: number;
    payload: JsonValue;
    createdAt: Date;
    changedAt: Date;
    deletedAt: Date | null;
  },
) {
  await tx.orm.public.AccountDataChange.create(input);
}

/**
 * Earlier versions are never read again: a client replaying the feed only needs the latest one,
 * which gets a higher sequence number. Dropping them bounds storage and erases deleted content.
 */
async function dropChanges(
  tx: PostgresTransactionContext<Contract>,
  accountId: SessionPrincipal["accountId"],
  recordId: string,
) {
  await tx.orm.public.AccountDataChange.where({ accountId, recordId }).deleteAndCount();
}

@Injectable()
export class AccountDataService {
  constructor(
    private readonly db: Database,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async list(
    session: SessionPrincipal,
    query: AccountDataListQuery,
  ): Promise<{ records: AccountDataRecord[]; next: string | null }> {
    const limit = query.limit ?? DEFAULT_PAGE_SIZE;
    const { client } = this.db;
    const kind: string = query.kind ?? "";
    const after: string = query.cursor ?? "";
    const measured = await client.query(
      client.raw.sql`
        SELECT id, octet_length(payload::text) AS bytes FROM "public"."AccountRecord"
        WHERE "accountId" = ${session.accountId}::uuid AND "deletedAt" IS NULL
          AND (${kind}::text = '' OR kind::text = ${kind}::text)
          AND (${after}::text = '' OR id > NULLIF(${after}::text, '')::uuid)
        ORDER BY id LIMIT ${limit + 1}
      `
        .returnsRow({ id: "pg/uuid@1", bytes: "pg/int4@1" })
        .build(),
    );
    const { page, hasMore } = cutPage([...measured], limit);
    if (!page.length) return { records: [], next: null };
    // Ordered by id, which never changes, so a write between pages cannot hide a record.
    const rows = await this.db.orm.public.AccountRecord.where((record) =>
      and(
        record.accountId.eq(session.accountId),
        record.deletedAt.isNull(),
        record.id.in(page.map((row) => row.id)),
      ),
    )
      .orderBy((record) => record.id.asc())
      .all();
    return { records: rows.map(toApiRecord), next: hasMore ? page[page.length - 1]!.id : null };
  }

  async feed(session: SessionPrincipal, query: AccountDataFeedQuery): Promise<AccountDataFeed> {
    const limit = query.limit ?? 50;
    const { client } = this.db;
    const kind: string = query.kind ?? "";
    // Sequence numbers start at one.
    const cursor: string = query.cursor ?? "-1";
    const measured = await client.query(
      client.raw.sql`
        SELECT seq::text AS seq, octet_length(payload::text) AS bytes
        FROM "public"."AccountDataChange"
        WHERE "accountId" = ${session.accountId}::uuid
          AND (${kind}::text = '' OR kind::text = ${kind}::text)
          AND "AccountDataChange".seq > ${cursor}::bigint
        ORDER BY "AccountDataChange".seq LIMIT ${limit + 1}
      `
        .returnsRow({ seq: "pg/text@1", bytes: "pg/int4@1" })
        .build(),
    );
    const { page, hasMore } = cutPage([...measured], limit);
    if (!page.length) return { changes: [], next: query.cursor ?? null, hasMore: false };
    const rows = await this.db.orm.public.AccountDataChange.where((change) =>
      and(
        change.accountId.eq(session.accountId),
        change.seq.in(page.map((row) => BigInt(row.seq))),
      ),
    )
      .orderBy((change) => change.seq.asc())
      .all();
    // A row replaced since it was measured has a newer change further on.
    return { changes: rows.map(toApiChange), next: page[page.length - 1]!.seq, hasMore };
  }

  async get(
    session: SessionPrincipal,
    kind: AccountDataType,
    id: string,
  ): Promise<AccountDataRecord> {
    const row = await this.db.orm.public.AccountRecord.where({
      accountId: session.accountId,
      kind,
      id,
    }).first();
    if (!row || row.deletedAt) throw new ApiError("NOT_FOUND");
    return toApiRecord(row);
  }

  async create(session: SessionPrincipal, input: AccountDataCreate): Promise<AccountDataRecord> {
    return retrySerializableTransaction(this.db, async (tx) => {
      await lockAccount(tx, session, this.clock());
      const now = this.clock();
      const payload = toJsonValue(input.payload);
      await this.requireRoom(tx, session, payload);
      const record = await tx.orm.public.AccountRecord.create({
        accountId: session.accountId,
        kind: input.kind,
        revision: 1,
        payload,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      });
      await appendChange(tx, {
        accountId: session.accountId,
        recordId: record.id,
        kind: input.kind,
        revision: record.revision,
        payload,
        createdAt: record.createdAt,
        changedAt: now,
        deletedAt: null,
      });
      return toApiRecord(record);
    });
  }

  async update(
    session: SessionPrincipal,
    kind: AccountDataType,
    id: string,
    input: AccountDataUpdate,
  ): Promise<AccountDataRecord> {
    return retrySerializableTransaction(this.db, async (tx) => {
      await lockAccount(tx, session, this.clock());
      const current = await tx.orm.public.AccountRecord.where({
        accountId: session.accountId,
        kind,
        id,
      }).first();
      if (!current || current.deletedAt) throw new ApiError("NOT_FOUND");
      if (current.revision !== input.baseRevision) throw new ApiError("CONFLICT");
      const now = this.clock();
      const payload = toJsonValue(input.payload);
      const revision = current.revision + 1;
      await this.requireRoom(tx, session, payload, current.id);
      const updated = await tx.orm.public.AccountRecord.where({
        id: current.id,
        accountId: session.accountId,
        revision: input.baseRevision,
        deletedAt: null,
      }).updateFirst({
        revision,
        payload,
        updatedAt: now,
      });
      if (!updated) throw new ApiError("CONFLICT");
      await dropChanges(tx, session.accountId, current.id);
      await appendChange(tx, {
        accountId: session.accountId,
        recordId: current.id,
        kind,
        revision,
        payload,
        createdAt: current.createdAt,
        changedAt: now,
        deletedAt: null,
      });
      return toApiRecord(updated);
    });
  }

  async remove(
    session: SessionPrincipal,
    kind: AccountDataType,
    id: string,
    baseRevision: number,
  ): Promise<void> {
    await retrySerializableTransaction(this.db, async (tx) => {
      await lockAccount(tx, session, this.clock());
      const current = await tx.orm.public.AccountRecord.where({
        accountId: session.accountId,
        kind,
        id,
      }).first();
      if (!current) throw new ApiError("NOT_FOUND");
      if (current.deletedAt) return;
      if (current.revision !== baseRevision) throw new ApiError("CONFLICT");
      const now = this.clock();
      const revision = current.revision + 1;
      const deleted = await tx.orm.public.AccountRecord.where({
        id: current.id,
        accountId: session.accountId,
        revision: baseRevision,
        deletedAt: null,
      }).updateFirst({
        revision,
        payload: {},
        updatedAt: now,
        deletedAt: now,
      });
      if (!deleted) throw new ApiError("CONFLICT");
      await dropChanges(tx, session.accountId, current.id);
      await appendChange(tx, {
        accountId: session.accountId,
        recordId: current.id,
        kind,
        revision,
        payload: {},
        createdAt: current.createdAt,
        changedAt: now,
        deletedAt: now,
      });
    });
  }

  /** Refuses a write that would take the account past its record or byte limit. */
  private async requireRoom(
    tx: PostgresTransactionContext<Contract>,
    session: SessionPrincipal,
    payload: JsonValue,
    replacing?: string,
  ) {
    const replacedId: string = replacing ?? "";
    const usage = await tx.query(
      this.db.client.raw.sql`
        SELECT count(*)::int AS records,
          coalesce(sum(pg_column_size(payload)), 0)::int AS bytes,
          coalesce(sum(pg_column_size(payload)) FILTER (WHERE id = NULLIF(${replacedId}::text, '')::uuid), 0)::int
            AS replaced
        FROM "public"."AccountRecord"
        WHERE "accountId" = ${session.accountId}::uuid AND "deletedAt" IS NULL
      `
        .returnsRow({ records: "pg/int4@1", bytes: "pg/int4@1", replaced: "pg/int4@1" })
        .build(),
    );
    const [{ records, bytes, replaced }] = [...usage] as [
      { records: number; bytes: number; replaced: number },
    ];
    const size = Buffer.byteLength(JSON.stringify(payload));
    // An account over a limit can still shrink or delete what it has.
    if (replacing && size <= replaced) return;
    if (!replacing && records >= ACCOUNT_RECORD_LIMIT) throw new ApiError("QUOTA_EXCEEDED");
    if (bytes - replaced + size > ACCOUNT_RECORD_BYTE_LIMIT) throw new ApiError("QUOTA_EXCEEDED");
  }
}
