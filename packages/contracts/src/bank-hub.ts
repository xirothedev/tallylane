import { z } from "zod";

export const bankHubStatusSchema = z.strictObject({
  enabled: z.literal(false),
  provider: z.literal("bank_hub"),
  mode: z.literal("incoming_only"),
  verification: z.literal("unverified"),
  reason: z.enum(["disabled", "contract_terms_coverage_unverified"]),
});
export type BankHubStatus = z.infer<typeof bankHubStatusSchema>;
