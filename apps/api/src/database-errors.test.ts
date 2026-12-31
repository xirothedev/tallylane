import { describe, expect, it } from "vitest";
import type { Database } from "./database.js";
import { sqlState } from "./database-errors.js";
import { retrySerializableTransaction } from "./identity/identity-transaction.js";

function wrappedCommitError(sqlStateValue: string) {
  return Object.assign(new Error("Transaction commit failed"), {
    code: "RUNTIME.TRANSACTION_COMMIT_FAILED",
    details: {
      commitError: Object.assign(new Error("conflict"), { sqlState: sqlStateValue }),
    },
  });
}

describe("sqlState", () => {
  it("reads serialization failures wrapped by the ORM commit error", () => {
    expect(sqlState(wrappedCommitError("40001"))).toBe("40001");
  });

  it("returns undefined for unrelated errors", () => {
    expect(sqlState(new Error("boom"))).toBeUndefined();
    expect(sqlState(null)).toBeUndefined();
  });
});

describe("retrySerializableTransaction", () => {
  it("retries wrapped commit serialization failures", async () => {
    let attempts = 0;
    const database = {
      client: {
        transaction: async <T>(operation: () => Promise<T>): Promise<T> => {
          attempts += 1;
          if (attempts === 1) throw wrappedCommitError("40001");
          return operation();
        },
      },
    } as unknown as Database;

    await expect(retrySerializableTransaction(database, async () => "ok")).resolves.toBe("ok");
    expect(attempts).toBe(2);
  });

  it("does not retry unrelated errors", async () => {
    let attempts = 0;
    const database = {
      client: {
        transaction: async <T>(operation: () => Promise<T>): Promise<T> => {
          attempts += 1;
          return operation();
        },
      },
    } as unknown as Database;

    await expect(
      retrySerializableTransaction(database, async () => {
        throw new Error("bad request");
      }),
    ).rejects.toThrow("bad request");
    expect(attempts).toBe(1);
  });
});
