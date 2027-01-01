import { describe, expect, it } from "vitest";
import { readConfiguration } from "../src/configuration.js";
import type { Database } from "../src/database.js";
import { Operations } from "../src/operations/operations.js";

const now = new Date("2027-01-01T00:00:00Z");

// A deployed API reads the rollout from PostgreSQL. Only the newest revision matters here.
function operations(accepted: "true" | "false", revision?: object) {
  const query = { orderBy: () => ({ first: async () => revision ?? null }) };
  const database = { orm: { public: { RolloutRevision: { where: () => query } } } };
  const configuration = readConfiguration({
    API_ENV: "staging",
    DATABASE_URL: "postgresql://unused:unused@127.0.0.1:5432/unused",
    API_PUBLIC_URL: "https://api.tallylane.test",
    GOOGLE_CLIENT_ID: "app-audience.apps.googleusercontent.com",
    GOOGLE_SIGN_IN_ACCEPTED: accepted,
    ROLLOUT_ALLOWED: "google_sign_in",
  });
  return new Operations(database as unknown as Database, configuration, () => now);
}

describe("Google sign-in rollout on a deployed API", () => {
  it("stays closed until the owner accepts it", async () => {
    await expect(operations("false").requireEnabled("google_sign_in")).rejects.toThrow();
  });

  it("is open once accepted, with no staff revision", async () => {
    await expect(operations("true").requireEnabled("google_sign_in")).resolves.toBeUndefined();
  });

  it("can still be paused by staff", async () => {
    const paused = {
      capability: "google_sign_in",
      revision: 1,
      enabled: false,
      expiresAt: null,
    };
    await expect(operations("true", paused).requireEnabled("google_sign_in")).rejects.toThrow();
  });

  it("does not open other capabilities", async () => {
    await expect(operations("true").requireEnabled("remote_diagnostics")).rejects.toThrow();
  });
});
