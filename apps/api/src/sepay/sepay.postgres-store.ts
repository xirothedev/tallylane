import { and, or } from "@prisma/orm-postgres/orm-client";
import type { TransactionDecision } from "@tallylane/contracts";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import { requireCurrentSession } from "../identity/protected-proofs.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Models } from "../prisma/contract.d.js";
import { Database } from "../database.js";
import type {
  AddTransactionEvidenceInput,
  AddTransactionReviewInput,
  CreateSepayConnectionInput,
  CreateStoredTransactionInput,
  ListTransactionsOptions,
  SepayConnectionRecord,
  SepayCredentialDigests,
  SepayStore,
  StoredSepayTransaction,
} from "./sepay.store.js";
import type {
  PossibleDuplicateReason,
  SepayDirection,
  TransactionIdentity,
} from "./sepay.normalize.js";

type LedgerTransactionRow = Scalars<Models.public_LedgerTransaction>;
type SepayConnectionRow = Scalars<Models.public_SepayConnection>;

const UNIQUE_VIOLATION = "23505";
const DUPLICATE_CANDIDATE_LIMIT = 50;

function toConnectionRecord(row: SepayConnectionRow): SepayConnectionRecord {
  return {
    id: row.id,
    accountId: row.accountId,
    label: row.label,
    webhookTokenHash: row.webhookTokenHash,
    apiKeyHash: row.apiKeyHash,
    createdAt: row.createdAt,
    rotatedAt: row.rotatedAt,
    revokedAt: row.revokedAt,
    lastWebhookAt: row.lastWebhookAt,
  };
}

function toStoredTransaction(row: LedgerTransactionRow): StoredSepayTransaction {
  return {
    id: row.id,
    provider: row.provider,
    providerTransactionId: row.providerTransactionId,
    bankCode: row.bankCode,
    accountNumber: row.accountNumber,
    subAccount: row.subAccount,
    referenceCode: row.referenceCode,
    content: row.content,
    description: row.description,
    direction: row.direction as SepayDirection | null,
    amountMinorUnits: row.amountMinorUnits,
    accumulatedMinorUnits: row.accumulatedMinorUnits,
    currency: row.currency,
    occurredAt: row.occurredAt,
    receivedAt: row.receivedAt.toISOString(),
    possibleDuplicateOfId: row.possibleDuplicateOfId,
    possibleDuplicateReason: row.possibleDuplicateReason as PossibleDuplicateReason | null,
    review: null,
  };
}

export class PostgresSepayStore implements SepayStore {
  constructor(
    private readonly database: Database,
    private readonly orm: Database["orm"] = database.orm,
  ) {}

  async transaction<T>(operation: (store: SepayStore) => Promise<T>): Promise<T> {
    return retrySerializableTransaction(
      this.database,
      (tx) => operation(new PostgresSepayStore(this.database, tx.orm)),
      [UNIQUE_VIOLATION],
    );
  }

  async createConnection(input: CreateSepayConnectionInput): Promise<SepayConnectionRecord> {
    const row = await this.orm.public.SepayConnection.create({
      accountId: input.accountId,
      label: input.label,
      webhookTokenHash: input.webhookTokenHash,
      apiKeyHash: input.apiKeyHash,
      createdAt: input.createdAt,
    });
    return toConnectionRecord(row);
  }

  async listConnections(accountId: string): Promise<SepayConnectionRecord[]> {
    const rows = await this.orm.public.SepayConnection.where({ accountId })
      .orderBy((c) => c.createdAt.desc())
      .all();
    return rows.map(toConnectionRecord);
  }

  async findConnection(accountId: string, id: string): Promise<SepayConnectionRecord | null> {
    const row = await this.orm.public.SepayConnection.where({ accountId, id }).first();
    return row ? toConnectionRecord(row) : null;
  }

  async findConnectionByWebhookTokenHash(hash: string): Promise<SepayConnectionRecord | null> {
    const row = await this.orm.public.SepayConnection.where({ webhookTokenHash: hash })
      .where((c) => c.account.some((a) => a.deletionConfirmedAt.isNull()))
      .first();
    return row ? toConnectionRecord(row) : null;
  }

  async rotateConnection(
    accountId: string,
    id: string,
    credentials: SepayCredentialDigests,
    rotatedAt: Date,
  ): Promise<SepayConnectionRecord | null> {
    const row = await this.orm.public.SepayConnection.where({
      accountId,
      id,
      revokedAt: null,
    }).updateFirst({
      webhookTokenHash: credentials.webhookTokenHash,
      apiKeyHash: credentials.apiKeyHash,
      rotatedAt,
    });
    return row ? toConnectionRecord(row) : null;
  }

  async revokeConnection(accountId: string, id: string, revokedAt: Date): Promise<number> {
    return this.orm.public.SepayConnection.where({
      accountId,
      id,
      revokedAt: null,
    }).updateAndCount({ revokedAt });
  }

  async markWebhookReceived(connectionId: string, receivedAt: Date): Promise<void> {
    await this.orm.public.SepayConnection.where({ id: connectionId })
      .where((c) => or(c.lastWebhookAt.isNull(), c.lastWebhookAt.lt(receivedAt)))
      .updateAndCount({ lastWebhookAt: receivedAt });
  }

  async findTransactionByProviderTransactionId(
    accountId: string,
    provider: string,
    providerTransactionId: string,
  ): Promise<StoredSepayTransaction | null> {
    const row = await this.orm.public.LedgerTransaction.where({
      accountId,
      provider,
      providerTransactionId,
    }).first();
    if (row) return toStoredTransaction(row);
    const evidence = await this.orm.public.TransactionEvidence.where({
      accountId,
      provider,
      providerTransactionId,
    }).first();
    if (!evidence) return null;
    const linked = await this.orm.public.LedgerTransaction.where({
      accountId,
      id: evidence.transactionId,
    }).first();
    return linked ? toStoredTransaction(linked) : null;
  }

  async findTransactionByBankReferenceKey(
    accountId: string,
    bankReferenceKey: string,
  ): Promise<StoredSepayTransaction | null> {
    const row = await this.orm.public.LedgerTransaction.where({
      accountId,
      bankReferenceKey,
    }).first();
    return row ? toStoredTransaction(row) : null;
  }

  async findPossibleDuplicateCandidates(
    accountId: string,
    transaction: TransactionIdentity,
  ): Promise<StoredSepayTransaction[]> {
    const hasAmountContext = !!transaction.direction && transaction.amountMinorUnits != null;
    const currency = transaction.currency ?? null;
    const reference = transaction.referenceCode ?? null;
    if (!hasAmountContext && !reference) return [];
    const candidates = new Map<string, StoredSepayTransaction>();
    if (reference !== null) {
      const referenceRows = await this.orm.public.LedgerTransaction.where((t) =>
        and(t.accountId.eq(accountId), t.referenceCode.eq(reference)),
      )
        .orderBy((t) => t.seq.desc())
        .limit(DUPLICATE_CANDIDATE_LIMIT)
        .all();
      for (const row of referenceRows) candidates.set(row.id, toStoredTransaction(row));
    }
    if (hasAmountContext) {
      const amountRows = await this.orm.public.LedgerTransaction.where((t) =>
        and(
          t.accountId.eq(accountId),
          t.direction.eq(transaction.direction!),
          t.amountMinorUnits.eq(transaction.amountMinorUnits!),
          currency === null ? t.currency.isNull() : t.currency.eq(currency),
        ),
      )
        .orderBy((t) => t.seq.desc())
        .limit(DUPLICATE_CANDIDATE_LIMIT)
        .all();
      for (const row of amountRows) {
        if (!candidates.has(row.id)) candidates.set(row.id, toStoredTransaction(row));
      }
    }
    return [...candidates.values()];
  }

  async createTransaction(input: CreateStoredTransactionInput): Promise<StoredSepayTransaction> {
    const tx = input.transaction;
    const row = await this.orm.public.LedgerTransaction.create({
      accountId: input.accountId,
      provider: tx.provider,
      providerTransactionId: tx.providerTransactionId,
      bankCode: tx.bankCode ?? null,
      accountNumber: tx.accountNumber ?? null,
      subAccount: tx.subAccount ?? null,
      referenceCode: tx.referenceCode ?? null,
      content: tx.content ?? null,
      description: tx.description ?? null,
      direction: tx.direction ?? null,
      amountMinorUnits: tx.amountMinorUnits ?? null,
      accumulatedMinorUnits: tx.accumulatedMinorUnits ?? null,
      currency: tx.currency ?? null,
      occurredAt: tx.occurredAt ?? null,
      bankReferenceKey: input.bankReferenceKey,
      possibleDuplicateOfId: input.possibleDuplicateOfId,
      possibleDuplicateReason: input.possibleDuplicateReason,
      receivedAt: input.receivedAt,
    });
    return toStoredTransaction(row);
  }

  async requireSession(session: SessionPrincipal, now: Date): Promise<void> {
    await requireCurrentSession(this.orm, session, now);
  }

  async findTransaction(accountId: string, id: string): Promise<StoredSepayTransaction | null> {
    const row = await this.orm.public.LedgerTransaction.where({ accountId, id }).first();
    if (!row) return null;
    const [transaction] = await this.withReviews(accountId, [toStoredTransaction(row)]);
    return transaction!;
  }

  async addReview(input: AddTransactionReviewInput): Promise<void> {
    await this.orm.public.TransactionReview.create(input);
  }

  /** Attaches the newest review of each transaction; earlier ones stay as history. */
  private async withReviews(
    accountId: string,
    transactions: StoredSepayTransaction[],
  ): Promise<StoredSepayTransaction[]> {
    if (transactions.length === 0) return transactions;
    const rows = await this.orm.public.TransactionReview.where((review) =>
      and(
        review.accountId.eq(accountId),
        review.transactionId.in(transactions.map((transaction) => transaction.id)),
      ),
    )
      .orderBy((review) => review.revision.asc())
      .all();
    const latest = new Map(rows.map((row) => [row.transactionId, row]));
    return transactions.map((transaction) => {
      const row = latest.get(transaction.id);
      if (!row) return transaction;
      return {
        ...transaction,
        review: {
          decision: row.decision as TransactionDecision | null,
          revision: row.revision,
          reviewedAt: row.createdAt.toISOString(),
        },
      };
    });
  }

  async addEvidence(input: AddTransactionEvidenceInput): Promise<void> {
    await this.orm.public.TransactionEvidence.create({
      accountId: input.accountId,
      transactionId: input.transactionId,
      connectionId: input.connectionId,
      provider: input.provider,
      providerTransactionId: input.providerTransactionId,
      matchReason: input.matchReason,
      rawPayload: input.rawPayload,
      receivedAt: input.receivedAt,
    });
  }

  async listTransactions(
    accountId: string,
    options: ListTransactionsOptions,
  ): Promise<{ items: StoredSepayTransaction[]; next: string | null }> {
    const rows = await this.orm.public.LedgerTransaction.where((t) =>
      and(
        t.accountId.eq(accountId),
        ...(options.cursor === undefined ? [] : [t.seq.lt(options.cursor)]),
      ),
    )
      .orderBy((t) => t.seq.desc())
      .limit(options.limit + 1)
      .all();
    const items = rows.slice(0, options.limit).map(toStoredTransaction);
    return {
      items: await this.withReviews(accountId, items),
      next: rows.length > options.limit ? (rows[options.limit - 1]?.seq.toString() ?? null) : null,
    };
  }
}
