import { z } from "zod";

export const sepayWebhookTokenPattern = "^[A-Za-z0-9_-]{43}$";
export const sepayWebhookTokenSchema = z.string().regex(new RegExp(sepayWebhookTokenPattern));
export const sepayApiKeySchema = z.string().regex(/^sepay_[A-Za-z0-9_-]{43}$/);
export const sepayWebhookParamsSchema = z.strictObject({ token: sepayWebhookTokenSchema });
export const sepayConnectionRouteSchema = z.strictObject({ id: z.uuid() });

export const sepayConnectionLabelSchema = z.string().trim().min(1).max(80);
export const sepayConnectionSchema = z.strictObject({
  id: z.uuid(),
  label: sepayConnectionLabelSchema,
  status: z.enum(["active", "revoked"]),
  createdAt: z.iso.datetime(),
  rotatedAt: z.iso.datetime().nullable(),
  revokedAt: z.iso.datetime().nullable(),
  lastWebhookAt: z.iso.datetime().nullable(),
});
export const sepayConnectionListSchema = z.strictObject({
  connections: z.array(sepayConnectionSchema),
});
export const sepayConnectionCreateSchema = z.strictObject({
  label: sepayConnectionLabelSchema.optional(),
});
export const sepayConnectionRotateSchema = z.strictObject({});
export const sepayConnectionCredentialsSchema = z.strictObject({
  connection: sepayConnectionSchema,
  webhookUrl: z.url(),
  apiKey: sepayApiKeySchema,
});

export const sepayWebhookPayloadSchema = z.looseObject({
  id: z.union([z.string().min(1).max(255), z.number().int().nonnegative()]),
  gateway: z.string().max(128).nullable().optional(),
  transactionDate: z.string().max(64).nullable().optional(),
  accountNumber: z.string().max(64).nullable().optional(),
  subAccount: z.string().max(64).nullable().optional(),
  code: z.string().max(128).nullable().optional(),
  content: z.string().max(8192).nullable().optional(),
  transferType: z.string().max(16).nullable().optional(),
  description: z.string().max(8192).nullable().optional(),
  transferAmount: z
    .union([z.number().nonnegative().finite(), z.string().max(64)])
    .nullable()
    .optional(),
  accumulated: z
    .union([z.number().nonnegative().finite(), z.string().max(64)])
    .nullable()
    .optional(),
  referenceCode: z.string().max(128).nullable().optional(),
});
export type SepayWebhookPayload = z.infer<typeof sepayWebhookPayloadSchema>;
export const sepayWebhookReasonSchema = z.enum([
  "provider_transaction_id",
  "bank_reference",
  "amount_time_account",
  "bank_reference_context",
]);
export type SepayWebhookReason = z.infer<typeof sepayWebhookReasonSchema>;
export const sepayWebhookResponseSchema = z.strictObject({
  success: z.literal(true),
  duplicate: z.boolean(),
  possible: z.boolean(),
  reason: sepayWebhookReasonSchema.optional(),
});

export const transactionDirectionSchema = z.enum(["in", "out"]);
export const transactionSchema = z.strictObject({
  id: z.uuid(),
  provider: z.string().min(1).max(32),
  providerTransactionId: z.string().min(1).max(255),
  bankCode: z.string().max(128).nullable(),
  accountNumber: z.string().max(64).nullable(),
  subAccount: z.string().max(64).nullable(),
  referenceCode: z.string().max(128).nullable(),
  content: z.string().nullable(),
  description: z.string().nullable(),
  direction: transactionDirectionSchema.nullable(),
  amountMinorUnits: z
    .string()
    .regex(/^(0|[1-9][0-9]*)$/)
    .nullable(),
  accumulatedMinorUnits: z
    .string()
    .regex(/^(0|[1-9][0-9]*)$/)
    .nullable(),
  currency: z.string().min(1).max(3).nullable(),
  occurredAt: z.string().max(64).nullable(),
  possibleDuplicate: z.boolean(),
  possibleDuplicateOfId: z.uuid().nullable(),
  receivedAt: z.iso.datetime(),
});
export type Transaction = z.infer<typeof transactionSchema>;
const maxInt64 = 9_223_372_036_854_775_807n;
const transactionCursorSchema = z
  .string()
  .regex(/^(0|[1-9][0-9]{0,18})$/)
  .refine(
    (value) => !/^[0-9]+$/.test(value) || BigInt(value) <= maxInt64,
    "Cursor is out of range",
  );
export const transactionsFeedQuerySchema = z.strictObject({
  cursor: transactionCursorSchema.optional(),
  limit: z
    .string()
    .regex(/^(?:[1-9][0-9]?|100)$/)
    .transform(Number)
    .optional(),
});
export type TransactionsFeedQuery = z.infer<typeof transactionsFeedQuerySchema>;
export const transactionsFeedSchema = z.strictObject({
  items: z.array(transactionSchema),
  next: transactionCursorSchema.nullable(),
});
