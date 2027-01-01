import { describe, expect, it } from "vitest";
import { bankHubStatusSchema } from "@tallylane/contracts";
import { readConfiguration } from "../src/configuration.js";
import { BankHubPolicy } from "../src/bank-hub/bank-hub.policy.js";

function configuration(extra: Record<string, string> = {}) {
  return readConfiguration({
    API_ENV: "test",
    DATABASE_URL: "postgresql://synthetic:synthetic@127.0.0.1:55432/tallylane_test",
    ...extra,
  });
}

describe("Bank Hub feature flag", () => {
  it("stays disabled by default and models incoming-only constraints", () => {
    const status = bankHubStatusSchema.parse(new BankHubPolicy(configuration()).status());
    expect(status).toEqual({
      enabled: false,
      provider: "bank_hub",
      mode: "incoming_only",
      verification: "unverified",
      reason: "disabled",
    });
  });

  it("does not enable Bank Hub until contract terms and coverage are verified", () => {
    const status = bankHubStatusSchema.parse(
      new BankHubPolicy(configuration({ BANK_HUB_ENABLED: "true" })).status(),
    );
    expect(status).toMatchObject({
      enabled: false,
      mode: "incoming_only",
      verification: "unverified",
      reason: "contract_terms_coverage_unverified",
    });
  });
});
