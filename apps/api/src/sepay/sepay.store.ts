import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import type { SepayTransaction } from "./sepay.normalize.js";

export type StoredSepayTransaction = SepayTransaction & {
  id: string;
  receivedAt: string;
  possibleDuplicateOfId: string | null;
  possibleDuplicateReason: string | null;
};

export type SepayConnectionRecord = {
  id: string;
  accountId: string;
  label: string;
  webhookTokenHash: string;
  apiKeyHash: string;
  createdAt: Date;
  rotatedAt: Date | null;
  revokedAt: Date | null;
  lastWebhookAt: Date | null;
};

export type CreateSepayConnectionInput = {
  accountId: string;
  label: string;
  webhookTokenHash: string;
  apiKeyHash: string;
  createdAt: Date;
};

export type CreateStoredTransactionInput = {
  accountId: string;
  transaction: SepayTransaction;
  bankReferenceKey: string | null;
  possibleDuplicateOfId: string | null;
  possibleDuplicateReason: string | null;
  receivedAt: Date;
};

export type AddTransactionEvidenceInput = {
  accountId: string;
  transactionId: string;
  connectionId: string | null;
  provider: string;
  providerTransactionId: string;
  matchReason: string;
  rawPayload: JsonValue;
  receivedAt: Date;
};

export type ListTransactionsOptions = {
  cursor?: bigint;
  limit: number;
};

export const SEPAY_STORE = Symbol("SEPAY_STORE");

export interface SepayStore {
  transaction<T>(operation: (store: SepayStore) => Promise<T>): Promise<T>;

  createConnection(input: CreateSepayConnectionInput): Promise<SepayConnectionRecord>;
  listConnections(accountId: string): Promise<SepayConnectionRecord[]>;
  findConnection(accountId: string, id: string): Promise<SepayConnectionRecord | null>;
  findConnectionByWebhookTokenHash(hash: string): Promise<SepayConnectionRecord | null>;
  rotateConnection(
    accountId: string,
    id: string,
    credentials: { webhookTokenHash: string; apiKeyHash: string },
    rotatedAt: Date,
  ): Promise<SepayConnectionRecord | null>;
  revokeConnection(accountId: string, id: string, revokedAt: Date): Promise<number>;
  markWebhookReceived(connectionId: string, receivedAt: Date): Promise<void>;

  findTransactionByProviderTransactionId(
    accountId: string,
    provider: string,
    providerTransactionId: string,
  ): Promise<StoredSepayTransaction | null>;
  findTransactionByBankReferenceKey(
    accountId: string,
    bankReferenceKey: string,
  ): Promise<StoredSepayTransaction | null>;
  findPossibleDuplicateCandidates(
    accountId: string,
    transaction: SepayTransaction,
  ): Promise<StoredSepayTransaction[]>;
  createTransaction(input: CreateStoredTransactionInput): Promise<StoredSepayTransaction>;
  addEvidence(input: AddTransactionEvidenceInput): Promise<void>;
  listTransactions(
    accountId: string,
    options: ListTransactionsOptions,
  ): Promise<{ items: StoredSepayTransaction[]; next: string | null }>;
}
