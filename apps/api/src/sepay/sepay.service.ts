import { Inject, Injectable } from "@nestjs/common";
import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import {
  transactionSchema,
  type SepayWebhookPayload,
  type SepayWebhookReason,
  type Transaction,
  type TransactionDecision,
  type TransactionReviewUpdate,
  type TransactionsFeedQuery,
} from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import {
  bankReferenceKey,
  normalizeBankReference,
  normalizedBankCode,
  sepayDuplicateDecision,
  type PossibleDuplicateReason,
  type SepayDirection,
  type SepayTransaction,
} from "./sepay.normalize.js";
import {
  SEPAY_STORE,
  type AddTransactionEvidenceInput,
  type EvidenceMatchReason,
  type SepayConnectionRecord,
  type SepayStore,
  type StoredSepayTransaction,
} from "./sepay.store.js";

export type { SepayWebhookPayload } from "@tallylane/contracts";

const MAX_SIGNED_INT64 = 9_223_372_036_854_775_807n;

export type IngestResult = {
  duplicate: boolean;
  possible: boolean;
  reason?: SepayWebhookReason;
  transactionId: string;
};

type DuplicateIngestReason = Extract<
  SepayWebhookReason,
  "provider_transaction_id" | "bank_reference"
>;

function toDirection(value: unknown): SepayDirection | null {
  if (value === "in" || value === "out") return value;
  return null;
}

function toMinorUnits(amount: unknown): bigint | null {
  if (amount == null || amount === "") return null;
  if (typeof amount === "number") {
    if (!Number.isSafeInteger(amount) || amount < 0) return null;
    const value = BigInt(amount);
    return value <= MAX_SIGNED_INT64 ? value : null;
  }
  const raw = String(amount).trim();
  if (!/^[0-9]+$/.test(raw)) return null;
  const value = BigInt(raw);
  return value <= MAX_SIGNED_INT64 ? value : null;
}

function normalizeProviderId(id: SepayWebhookPayload["id"]): string | null {
  if (typeof id === "number") {
    if (!Number.isSafeInteger(id) || id < 0) return null;
    return String(id);
  }
  if (typeof id !== "string") return null;
  const value = id.trim();
  if (!value || value.length > 255) return null;
  return value;
}

export function normalizeSepayWebhook(payload: SepayWebhookPayload): SepayTransaction {
  const providerTransactionId = normalizeProviderId(payload.id);
  if (!providerTransactionId) throw new ApiError("INVALID_REQUEST");
  return {
    provider: "sepay",
    providerTransactionId,
    bankCode: normalizedBankCode(payload.gateway),
    accountNumber: payload.accountNumber ?? null,
    subAccount: payload.subAccount ?? null,
    referenceCode: normalizeBankReference(payload.referenceCode),
    content: payload.content ?? null,
    description: payload.description ?? null,
    direction: toDirection(payload.transferType),
    amountMinorUnits: toMinorUnits(payload.transferAmount),
    accumulatedMinorUnits: toMinorUnits(payload.accumulated),
    currency: "VND",
    occurredAt: payload.transactionDate ?? null,
  };
}

function payloadJson(payload: SepayWebhookPayload): JsonValue {
  return JSON.parse(JSON.stringify(payload)) as JsonValue;
}

/** SePay redelivers a rejected webhook, so text PostgreSQL cannot store is cleaned, not refused. */
function storable<T>(value: T): T {
  if (typeof value === "string") return value.replaceAll("\0", "").toWellFormed() as T;
  if (Array.isArray(value)) return value.map(storable) as T;
  if (typeof value !== "object" || value === null) return value;
  return Object.fromEntries(
    Object.entries(value).map(([key, item]) => [storable(key), storable(item)]),
  ) as T;
}

function toApiTransaction(transaction: StoredSepayTransaction): Transaction {
  return transactionSchema.parse({
    id: transaction.id,
    provider: transaction.provider,
    providerTransactionId: transaction.providerTransactionId,
    bankCode: transaction.bankCode ?? null,
    accountNumber: transaction.accountNumber ?? null,
    subAccount: transaction.subAccount ?? null,
    referenceCode: transaction.referenceCode ?? null,
    content: transaction.content ?? null,
    description: transaction.description ?? null,
    direction: transaction.direction ?? null,
    amountMinorUnits:
      transaction.amountMinorUnits == null ? null : transaction.amountMinorUnits.toString(),
    accumulatedMinorUnits:
      transaction.accumulatedMinorUnits == null
        ? null
        : transaction.accumulatedMinorUnits.toString(),
    currency: transaction.currency ?? null,
    occurredAt: transaction.occurredAt ?? null,
    possibleDuplicate: transaction.possibleDuplicateOfId !== null,
    possibleDuplicateOfId: transaction.possibleDuplicateOfId,
    receivedAt: transaction.receivedAt,
    review: transaction.review,
  });
}

/** An outflow can never be income or a refund, and an inflow can never be an expense. */
function allows(transaction: StoredSepayTransaction, decision: TransactionDecision): boolean {
  if (decision === "duplicate") return transaction.possibleDuplicateOfId !== null;
  if (transaction.amountMinorUnits == null || transaction.amountMinorUnits <= 0n) return false;
  if (decision === "internal_transfer") return transaction.direction != null;
  return transaction.direction === (decision === "expense" ? "out" : "in");
}

@Injectable()
export class SepayService {
  constructor(
    @Inject(SEPAY_STORE) private readonly store: SepayStore,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async ingest(
    connection: SepayConnectionRecord,
    received: SepayWebhookPayload,
  ): Promise<IngestResult> {
    const payload = storable(received);
    const transaction = normalizeSepayWebhook(payload);
    const rawPayload = payloadJson(payload);
    const referenceKey = bankReferenceKey(transaction);
    const receivedAt = this.clock();

    const result = await this.store.transaction(async (store): Promise<IngestResult> => {
      const evidence = (
        transactionId: string,
        matchReason: EvidenceMatchReason,
      ): AddTransactionEvidenceInput => ({
        accountId: connection.accountId,
        transactionId,
        connectionId: connection.id,
        provider: transaction.provider,
        providerTransactionId: transaction.providerTransactionId,
        matchReason,
        rawPayload,
        receivedAt,
      });
      const duplicateResult = async (
        transactionId: string,
        reason: DuplicateIngestReason,
        evidenceMatchReason?: EvidenceMatchReason,
      ): Promise<IngestResult> => {
        if (evidenceMatchReason) {
          await store.addEvidence(evidence(transactionId, evidenceMatchReason));
        }
        return { duplicate: true, possible: false, reason, transactionId };
      };

      const existingProvider = await store.findTransactionByProviderTransactionId(
        connection.accountId,
        transaction.provider,
        transaction.providerTransactionId,
      );
      if (existingProvider) {
        return duplicateResult(existingProvider.id, "provider_transaction_id");
      }

      if (referenceKey) {
        const existingReference = await store.findTransactionByBankReferenceKey(
          connection.accountId,
          referenceKey,
        );
        if (existingReference) {
          return duplicateResult(
            existingReference.id,
            "bank_reference",
            "bank_reference_duplicate",
          );
        }
      }

      const candidates = await store.findPossibleDuplicateCandidates(
        connection.accountId,
        transaction,
      );
      let possible: { transactionId: string; reason: PossibleDuplicateReason } | undefined;
      for (const candidate of candidates) {
        const decision = sepayDuplicateDecision(transaction, candidate);
        if (decision.kind === "duplicate") {
          return duplicateResult(candidate.id, decision.reason, "bank_reference_duplicate");
        }
        if (decision.kind === "possible") {
          const preferReference =
            decision.reason === "bank_reference_context" &&
            possible?.reason !== "bank_reference_context";
          if (!possible || preferReference) {
            possible = { transactionId: candidate.id, reason: decision.reason };
          }
        }
      }

      const created = await store.createTransaction({
        accountId: connection.accountId,
        transaction,
        bankReferenceKey: referenceKey,
        possibleDuplicateOfId: possible?.transactionId ?? null,
        possibleDuplicateReason: possible?.reason ?? null,
        receivedAt,
      });
      await store.addEvidence(evidence(created.id, "primary"));
      return {
        duplicate: false,
        possible: !!possible,
        ...(possible ? { reason: possible.reason } : {}),
        transactionId: created.id,
      };
    });
    // Every delivery updates this one row, so inside the transaction it would make concurrent
    // deliveries conflict. The transaction is already stored; losing the timestamp is harmless.
    try {
      await this.store.markWebhookReceived(connection.id, receivedAt);
    } catch {
      console.error(JSON.stringify({ event: "sepay_last_webhook_not_recorded" }));
    }
    return result;
  }

  /** Records the owner's decision. Only an explicit request reaches this; nothing infers one. */
  async review(
    session: SessionPrincipal,
    id: string,
    input: TransactionReviewUpdate,
  ): Promise<Transaction> {
    return this.store.transaction(async (store) => {
      const now = this.clock();
      await store.requireSession(session, now);
      const current = await store.findTransaction(session.accountId, id);
      if (!current) throw new ApiError("NOT_FOUND");
      const revision = current.review?.revision ?? 0;
      // The same write again, after its response was lost.
      if (revision === input.baseRevision + 1 && current.review?.decision === input.decision) {
        return toApiTransaction(current);
      }
      if (revision !== input.baseRevision) throw new ApiError("CONFLICT");
      if (input.decision !== null && !allows(current, input.decision)) {
        throw new ApiError("INVALID_REQUEST");
      }
      await store.addReview({
        accountId: session.accountId,
        transactionId: id,
        revision: revision + 1,
        decision: input.decision,
        createdAt: now,
      });
      return toApiTransaction({
        ...current,
        review: {
          decision: input.decision,
          revision: revision + 1,
          reviewedAt: now.toISOString(),
        },
      });
    });
  }

  async feed(
    session: SessionPrincipal,
    query: TransactionsFeedQuery,
  ): Promise<{ items: Transaction[]; next: string | null }> {
    let cursor: bigint | undefined;
    if (query.cursor !== undefined) {
      cursor = BigInt(query.cursor);
      if (cursor > MAX_SIGNED_INT64) throw new ApiError("INVALID_REQUEST");
    }
    const { items, next } = await this.store.listTransactions(session.accountId, {
      cursor,
      limit: query.limit ?? 50,
    });
    return { items: items.map(toApiTransaction), next };
  }
}
