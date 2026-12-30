import { Inject, Injectable } from "@nestjs/common";
import { bankHubStatusSchema, type BankHubStatus } from "@tallylane/contracts";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";

export interface BankHubAdapter {
  readonly provider: "bank_hub";
  readonly mode: "incoming_only";
  readonly verification: "unverified" | "verified";
}

/**
 * Bank Hub is modelled but intentionally unverified. Contract terms,
 * bank-by-bank coverage, retention, and data-permission review must be
 * recorded before this adapter can be marked verified.
 */
export const BANK_HUB_ADAPTER: BankHubAdapter = {
  provider: "bank_hub",
  mode: "incoming_only",
  verification: "unverified",
};

@Injectable()
export class BankHubPolicy {
  constructor(@Inject(API_CONFIGURATION) private readonly config: ApiConfiguration) {}

  status(): BankHubStatus {
    const requested = this.config.BANK_HUB_ENABLED === "true";
    const verification = BANK_HUB_ADAPTER.verification;
    const enabled = requested && verification === "verified";
    return bankHubStatusSchema.parse({
      enabled,
      provider: BANK_HUB_ADAPTER.provider,
      mode: BANK_HUB_ADAPTER.mode,
      verification,
      reason: enabled ? "available" : requested ? "contract_terms_coverage_unverified" : "disabled",
    });
  }
}
