import { Inject, Injectable } from "@nestjs/common";
import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { PostgresClient, PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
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
import { requireCurrentSession } from "../identity/protected-proofs.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import type { Contract, Models } from "../prisma/contract.d.js";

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

@Injectable()
export class AccountDataService {
  constructor(
    private readonly db: Database,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async list(
    session: SessionPrincipal,
    query: AccountDataListQuery,
  ): Promise<{ records: AccountDataRecord[] }> {
    const rows = await this.db.orm.public.AccountRecord.where((record) =>
      and(
        record.accountId.eq(session.accountId),
        record.deletedAt.isNull(),
        ...(query.kind ? [record.kind.eq(query.kind)] : []),
      ),
    )
      .orderBy([(record) => record.updatedAt.desc(), (record) => record.id.asc()])
      .all();
    return { records: rows.map(toApiRecord) };
  }

  async feed(session: SessionPrincipal, query: AccountDataFeedQuery): Promise<AccountDataFeed> {
    const cursor = query.cursor === undefined ? undefined : BigInt(query.cursor);
    const limit = query.limit ?? 50;
    const rows = await this.db.orm.public.AccountDataChange.where((change) =>
      and(
        change.accountId.eq(session.accountId),
        ...(cursor === undefined ? [] : [change.seq.gt(cursor)]),
        ...(query.kind ? [change.kind.eq(query.kind)] : []),
      ),
    )
      .orderBy((change) => change.seq.asc())
      .limit(limit + 1)
      .all();
    const page = rows.slice(0, limit);
    const changes = page.map(toApiChange);
    const next = changes.length ? changes[changes.length - 1]!.seq : (query.cursor ?? null);
    return { changes, next };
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
      await this.lockAccount(tx, session);
      const now = this.clock();
      const payload = toJsonValue(input.payload);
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
      await this.lockAccount(tx, session);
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
      await this.lockAccount(tx, session);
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
      // The feed replays from the start after a cache reset, so earlier versions must go too.
      await tx.orm.public.AccountDataChange.where({
        accountId: session.accountId,
        recordId: current.id,
      }).updateAndCount({ payload: {} });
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

  private async lockAccount(tx: PostgresTransactionContext<Contract>, session: SessionPrincipal) {
    await requireCurrentSession(tx.orm as PostgresClient<Contract>["orm"], session, this.clock());
    const locked = await tx.orm.public.AppAccount.where((account) =>
      and(account.id.eq(session.accountId), account.deletionConfirmedAt.isNull()),
    )
      .forUpdate()
      .select("id")
      .first();
    if (!locked) throw new ApiError("UNAUTHORIZED");
  }
}
