import type { SepayTransaction } from "./sepay.normalize.js";

export type StoredSepayTransaction = SepayTransaction & {
  receivedAt: string;
  rawId: string;
};

export const SEPAY_STORE = Symbol("SEPAY_STORE");

export interface SepayStore {
  findByProviderTransactionId(id: string): Promise<StoredSepayTransaction | null>;
  list(): Promise<StoredSepayTransaction[]>;
  save(tx: StoredSepayTransaction): Promise<void>;
}

export class InMemorySepayStore implements SepayStore {
  private readonly items: StoredSepayTransaction[] = [];

  async findByProviderTransactionId(id: string): Promise<StoredSepayTransaction | null> {
    return this.items.find((item) => item.providerTransactionId === id) ?? null;
  }

  async list(): Promise<StoredSepayTransaction[]> {
    return [...this.items].reverse();
  }

  async save(tx: StoredSepayTransaction): Promise<void> {
    this.items.push(tx);
  }
}
