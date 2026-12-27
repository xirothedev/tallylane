import { Inject, Injectable } from "@nestjs/common";
import { ApiError } from "../http/api-error.filter.js";
import {
  canonicalBankCode,
  normalizeBankReference,
  sepayDuplicateDecision,
  type SepayDirection,
  type SepayTransaction,
} from "./sepay.normalize.js";
import { SEPAY_STORE, type SepayStore, type StoredSepayTransaction } from "./sepay.store.js";

export type SepayWebhookPayload = {
  id?: number | string;
  gateway?: string | null;
  transactionDate?: string | null;
  accountNumber?: string | null;
  subAccount?: string | null;
  code?: string | null;
  content?: string | null;
  transferType?: string | null;
  description?: string | null;
  transferAmount?: number | string | null;
  accumulated?: number | string | null;
  referenceCode?: string | null;
};

function toDirection(value: unknown): SepayDirection | null {
  if (value === "in" || value === "out") return value;
  return null;
}

function toMinorUnits(amount: unknown): bigint | null {
  if (amount == null || amount === "") return null;
  if (typeof amount === "number") {
    if (!Number.isFinite(amount) || !Number.isInteger(amount) || amount < 0) return null;
    return BigInt(amount);
  }
  const raw = String(amount).trim();
  if (!/^[0-9]+(?:\.[0-9]+)?$/.test(raw)) return null;
  const [whole] = raw.split(".");
  return BigInt(whole);
}

export function normalizeSepayWebhook(payload: SepayWebhookPayload): StoredSepayTransaction {
  const id = payload.id;
  if (id === undefined || id === null || String(id).trim() === "") {
    throw new ApiError("INVALID_REQUEST");
  }
  return {
    provider: "sepay",
    providerTransactionId: String(id),
    bankCode: canonicalBankCode(payload.gateway) ?? payload.gateway ?? null,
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
    receivedAt: new Date().toISOString(),
    rawId: String(id),
  };
}

@Injectable()
export class SepayService {
  constructor(@Inject(SEPAY_STORE) private readonly store: SepayStore) {}

  async ingest(payload: SepayWebhookPayload): Promise<{ ok: true; duplicate: boolean; possible?: boolean; reason?: string }> {
    const tx = normalizeSepayWebhook(payload);
    const existing = await this.store.findByProviderTransactionId(tx.providerTransactionId);
    if (existing) {
      const decision = sepayDuplicateDecision(tx, existing);
      return { ok: true, duplicate: decision.kind === "duplicate", possible: decision.kind === "possible", reason: decision.reason };
    }

    // Check reference-based dedup against stored items.
    const items = await this.store.list();
    let possibleReason: string | undefined;
    for (const item of items) {
      const decision = sepayDuplicateDecision(tx, item);
      if (decision.kind === "duplicate") {
        return { ok: true, duplicate: true, reason: decision.reason };
      }
      if (decision.kind === "possible" && !possibleReason) possibleReason = decision.reason;
    }

    await this.store.save(tx);
    return { ok: true, duplicate: false, possible: !!possibleReason, reason: possibleReason };
  }

  async list(): Promise<StoredSepayTransaction[]> {
    return this.store.list();
  }
}
