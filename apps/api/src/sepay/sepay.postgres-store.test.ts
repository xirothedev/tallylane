import { describe, expect, it } from "vitest";
import type { Database } from "../database.js";
import { PostgresSepayStore } from "./sepay.postgres-store.js";

describe("PostgresSepayStore.transaction", () => {
  it.each(["40001", "23505"])("retries wrapped commit conflict %s", async (state) => {
    let attempts = 0;
    const database = {
      orm: {},
      client: {
        transaction: async <T>(
          operation: (tx: { orm: Database["orm"] }) => Promise<T>,
        ): Promise<T> => {
          attempts += 1;
          if (attempts === 1) {
            throw Object.assign(new Error("Transaction commit failed"), {
              code: "RUNTIME.TRANSACTION_COMMIT_FAILED",
              details: {
                commitError: Object.assign(new Error("conflict"), { sqlState: state }),
              },
            });
          }
          return operation({ orm: {} as Database["orm"] });
        },
      },
    } as unknown as Database;
    const store = new PostgresSepayStore(database);

    await expect(store.transaction(async () => "ok")).resolves.toBe("ok");
    expect(attempts).toBe(2);
  });
});
