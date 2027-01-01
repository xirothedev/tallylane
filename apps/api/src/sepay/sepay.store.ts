import type { JsonValue } from "@prisma/orm-postgres/contract-types";
import type { TransactionReview } from "@tallylane/contracts";
import type { SessionPrincipal } from "../identity/identity.service.js";
import type {
  PossibleDuplicateReason,
  SepayTransaction,
  TransactionIdentity,
} from "./sepay.normalize.js";

export type EvidenceMatchReason = "primary" | "bank_reference_duplicate";

export type StoredSepayTransaction = TransactionIdentity & {
  id: string;
  receivedAt: string;
  possibleDuplicateOfId: string | null;
  possibleDuplicateReason: PossibleDuplicateReason | null;
  review: TransactionReview | null;
};

export type SepayCredentialDigests = {
  webhookTokenHash: string;
  apiKeyHash: string;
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

export type CreateSepayConnectionInput = SepayCredentialDigests & {
  accountId: string;
  label: string;
  createdAt: Date;
};

export type CreateStoredTransactionInput = {
  accountId: string;
  transaction: SepayTransaction;
  bankReferenceKey: string | null;
  possibleDuplicateOfId: string | null;
  possibleDuplicateReason: PossibleDuplicateReason | null;
  receivedAt: Date;
};

export type AddTransactionEvidenceInput = {
  accountId: string;
  transactionId: string;
  connectionId: string | null;
  provider: string;
  providerTransactionId: string;
  matchReason: EvidenceMatchReason;
  rawPayload: JsonValue;
  receivedAt: Date;
};

export type AddTransactionReviewInput = {
  accountId: string;
  transactionId: string;
  revision: number;
  decision: TransactionReview["decision"];
  createdAt: Date;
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
    credentials: SepayCredentialDigests,
    rotatedAt: Date,
  ): Promise<SepayConnectionRecord | null>;
  revokeConnection(accountId: string, id: string, revokedAt: Date): Promise<number>;
  markWebhookReceived(connectionId: string, receivedAt: Date): Promise<void>;

  /** Finds a canonical transaction by provider id, including bank-reference evidence links. */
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
    transaction: TransactionIdentity,
  ): Promise<StoredSepayTransaction[]>;
  createTransaction(input: CreateStoredTransactionInput): Promise<StoredSepayTransaction>;
  addEvidence(input: AddTransactionEvidenceInput): Promise<void>;
  requireSession(session: SessionPrincipal, now: Date): Promise<void>;
  findTransaction(accountId: string, id: string): Promise<StoredSepayTransaction | null>;
  addReview(input: AddTransactionReviewInput): Promise<void>;
  listTransactions(
    accountId: string,
    options: ListTransactionsOptions,
  ): Promise<{ items: StoredSepayTransaction[]; next: string | null }>;
}
