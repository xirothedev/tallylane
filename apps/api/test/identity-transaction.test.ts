import { describe, expect, it } from "vitest";
import type { Database } from "../src/database.js";
import { retrySerializableTransaction } from "../src/identity/identity-transaction.js";

describe("retrySerializableTransaction", () => {
  it("retries a wrapped commit-time serialization failure", async () => {
    let attempts = 0;
    const database = {
      client: {
        transaction: async (operation: () => Promise<string>) => {
          attempts += 1;
          if (attempts === 1) {
            throw {
              code: "RUNTIME.TRANSACTION_COMMIT_FAILED",
              cause: { cause: { code: "40001" } },
            };
          }
          return operation();
        },
      },
    } as unknown as Database;

    await expect(retrySerializableTransaction(database, async () => "ok")).resolves.toBe("ok");
    expect(attempts).toBe(2);
  });

  it("does not retry unrelated errors", async () => {
    const database = {
      client: {
        transaction: async () => {
          throw new Error("synthetic failure");
        },
      },
    } as unknown as Database;

    await expect(retrySerializableTransaction(database, async () => "ok")).rejects.toThrow(
      "synthetic failure",
    );
  });
});
