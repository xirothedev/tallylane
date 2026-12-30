import { z } from "zod";

export const bankHubStatusSchema = z.strictObject({
  enabled: z.boolean(),
  provider: z.literal("bank_hub"),
  mode: z.literal("incoming_only"),
  verification: z.enum(["unverified", "verified"]),
  reason: z.enum(["disabled", "contract_terms_coverage_unverified", "available"]),
});
export type BankHubStatus = z.infer<typeof bankHubStatusSchema>;
