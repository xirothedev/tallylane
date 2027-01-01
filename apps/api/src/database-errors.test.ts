import { describe, expect, it } from "vitest";
import type { Database } from "./database.js";
import { sqlState } from "./database-errors.js";
import { retrySerializableTransaction } from "./identity/identity-transaction.js";

function wrappedCommitError(sqlStateValue: string) {
  const conflict = Object.assign(new Error("conflict"), { sqlState: sqlStateValue });
  return Object.assign(new Error("Transaction commit failed", { cause: conflict }), {
    code: "RUNTIME.TRANSACTION_COMMIT_FAILED",
    details: { commitError: conflict },
    cause: conflict,
  });
}

describe("sqlState", () => {
  it("reads serialization failures wrapped by the ORM commit error", () => {
    expect(sqlState(wrappedCommitError("40001"))).toBe("40001");
  });

  it("reads a deadlock SQLSTATE through the ORM cause chain", () => {
    expect(
      sqlState({ code: "RUNTIME.TRANSACTION_COMMIT_FAILED", cause: { sqlState: "40P01" } }),
    ).toBe("40P01");
  });

  it("reads a connection SQLSTATE from driver metadata", () => {
    expect(sqlState({ code: "DRIVER.CONNECTION_FAILED", meta: { sqlState: "08006" } })).toBe(
      "08006",
    );
  });

  it("reads a rollback failure SQLSTATE", () => {
    expect(sqlState({ details: { rollbackError: { sqlState: "40001" } } })).toBe("40001");
  });

  it("returns undefined for unrelated errors", () => {
    expect(sqlState(new Error("boom"))).toBeUndefined();
    expect(sqlState(null)).toBeUndefined();
  });
});

describe("retrySerializableTransaction", () => {
  it.each(["40001", "40P01"])("retries wrapped commit serialization failure %s", async (state) => {
    let attempts = 0;
    const database = {
      client: {
        transaction: async <T>(operation: () => Promise<T>): Promise<T> => {
          attempts += 1;
          if (attempts === 1) throw wrappedCommitError(state);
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
