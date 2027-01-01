import { Inject, Injectable } from "@nestjs/common";
import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import { and } from "@prisma/orm-postgres/orm-client";
import type { PostgresClient, PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import {
  MANUAL_TRANSACTION_HISTORY_LIMIT,
  manualTransactionEntrySchema,
  manualTransactionSchema,
  type ManualTransaction,
  type ManualTransactionList,
  type ManualTransactionWrite,
} from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { requireCurrentSession } from "../identity/protected-proofs.js";
import type { Contract, Models } from "../prisma/contract.d.js";

type Row = Scalars<Models.public_ManualTransaction>;
type Transaction = PostgresTransactionContext<Contract>;

const toJson = (value: unknown) => JSON.parse(JSON.stringify(value)) as JsonValue;

function toApi(row: Row): ManualTransaction {
  return manualTransactionSchema.parse({
    id: row.transactionId,
    revision: row.revision,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
    entry: row.entry,
    history: row.history,
  });
}

/** Compares entries by their validated form, so key order in stored JSON does not matter. */
function sameEntry(stored: unknown, next: unknown): boolean {
  const canonical = (value: unknown) => JSON.stringify(manualTransactionEntrySchema.parse(value));
  return canonical(stored) === canonical(next);
}

@Injectable()
export class ManualTransactionsService {
  constructor(
    private readonly db: Database,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async list(session: SessionPrincipal): Promise<ManualTransactionList> {
    const rows = await this.db.orm.public.ManualTransaction.where({
      accountId: session.accountId,
    })
      .orderBy([(row) => row.createdAt.asc(), (row) => row.transactionId.asc()])
      .all();
    return { items: rows.map(toApi) };
  }

  /**
   * Creates or replaces one entry. Repeating a write that already succeeded returns the stored
   * entry, so a client that lost the response can retry it.
   */
  async write(
    session: SessionPrincipal,
    id: string,
    input: ManualTransactionWrite,
  ): Promise<ManualTransaction> {
    return retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      const current = await this.find(tx, session, id);
      const replayed = current?.revision === input.baseRevision + 1;
      if (current && replayed && sameEntry(current.entry, input.entry)) return toApi(current);
      if ((current?.revision ?? 0) !== input.baseRevision) {
        throw new ApiError(current ? "CONFLICT" : "NOT_FOUND");
      }
      if (input.completingDraft) await this.consumeDraft(tx, session, id, input.completingDraft);
      const now = this.clock();
      if (!current) {
        return toApi(
          await tx.orm.public.ManualTransaction.create({
            accountId: session.accountId,
            transactionId: id,
            revision: 1,
            entry: toJson(input.entry),
            history: [],
            createdAt: now,
            updatedAt: now,
          }),
        );
      }
      const previous = toApi(current);
      // Only recorded transactions keep earlier values; editing a draft is not a revision.
      const history =
        previous.entry.status === "recorded"
          ? [...previous.history, { replacedAt: now.toISOString(), entry: previous.entry }].slice(
              -MANUAL_TRANSACTION_HISTORY_LIMIT,
            )
          : previous.history;
      const updated = await tx.orm.public.ManualTransaction.where({
        accountId: session.accountId,
        transactionId: id,
        revision: input.baseRevision,
      }).updateFirst({
        revision: input.baseRevision + 1,
        entry: toJson(input.entry),
        history: toJson(history),
        updatedAt: now,
      });
      if (!updated) throw new ApiError("CONFLICT");
      return toApi(updated);
    });
  }

  /** Erases the entry, its earlier values and other entries' links to it. Repeats are harmless. */
  async remove(session: SessionPrincipal, id: string, baseRevision: number): Promise<void> {
    await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      const current = await this.find(tx, session, id);
      if (!current) return;
      if (current.revision !== baseRevision) throw new ApiError("CONFLICT");
      await this.scope(tx, session, id).deleteAndCount();
      await this.unlink(tx, session, id);
    });
  }

  private async consumeDraft(
    tx: Transaction,
    session: SessionPrincipal,
    target: string,
    draft: { id: string; revision: number },
  ) {
    if (draft.id === target) throw new ApiError("INVALID_REQUEST");
    const row = await this.find(tx, session, draft.id);
    if (!row || row.revision !== draft.revision) throw new ApiError("CONFLICT");
    if (manualTransactionEntrySchema.parse(row.entry).status !== "draft") {
      throw new ApiError("CONFLICT");
    }
    await this.scope(tx, session, draft.id).deleteAndCount();
  }

  private async unlink(tx: Transaction, session: SessionPrincipal, removed: string) {
    const rows = await tx.orm.public.ManualTransaction.where({
      accountId: session.accountId,
    }).all();
    for (const row of rows) {
      const record = toApi(row);
      const strip = (entry: ManualTransaction["entry"]) => ({
        ...entry,
        possibleDuplicateOf: entry.possibleDuplicateOf.filter((other) => other !== removed),
      });
      const linked = [record.entry, ...record.history.map((item) => item.entry)].some((entry) =>
        entry.possibleDuplicateOf.includes(removed),
      );
      if (!linked) continue;
      await this.scope(tx, session, record.id).updateAndCount({
        entry: toJson(strip(record.entry)),
        history: toJson(record.history.map((item) => ({ ...item, entry: strip(item.entry) }))),
      });
    }
  }

  private scope(tx: Transaction, session: SessionPrincipal, id: string) {
    return tx.orm.public.ManualTransaction.where((row) =>
      and(row.accountId.eq(session.accountId), row.transactionId.eq(id)),
    );
  }

  private find(tx: Transaction, session: SessionPrincipal, id: string) {
    return this.scope(tx, session, id).first();
  }

  private async lockAccount(tx: Transaction, session: SessionPrincipal) {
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
