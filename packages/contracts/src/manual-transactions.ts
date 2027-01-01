import { z } from "zod";
import { pageLimitSchema } from "./account-data.js";

/** Earlier versions kept with a record; older ones are dropped. */
export const MANUAL_TRANSACTION_HISTORY_LIMIT = 50;

const maxInt64 = 9_223_372_036_854_775_807n;
const text = (max: number) => z.string().max(max);

export const manualTransactionEntrySchema = z
  .strictObject({
    status: z.enum(["draft", "recorded"]),
    amountText: text(64),
    amountConvention: z.enum(["vietnamese", "english"]),
    currency: z.string().regex(/^[A-Z]{3}$/),
    amountMinorUnits: z
      .string()
      .regex(/^(0|[1-9][0-9]{0,18})$/)
      .refine((value) => !/^[0-9]+$/.test(value) || BigInt(value) <= maxInt64, "Out of range")
      .nullable(),
    direction: z.enum(["unresolved", "inflow", "outflow"]),
    meaning: z.enum(["unresolved", "expense", "income", "transfer", "refund"]),
    amountConfirmed: z.boolean(),
    directionConfirmed: z.boolean(),
    meaningConfirmed: z.boolean(),
    categoryConfirmed: z.boolean(),
    category: text(200),
    note: text(4_000),
    account: text(200),
    source: text(200),
    occurredAt: z.iso.datetime(),
    timeZone: z.string().min(1).max(64),
    photoFingerprints: z.array(z.string().min(1).max(128)).max(50),
    possibleDuplicateOf: z.array(z.uuid()).max(50),
  })
  .superRefine((entry, context) => {
    if (entry.status !== "recorded") return;
    const complete =
      entry.amountMinorUnits !== null &&
      entry.amountMinorUnits !== "0" &&
      entry.direction !== "unresolved" &&
      entry.meaning !== "unresolved" &&
      entry.amountConfirmed &&
      entry.directionConfirmed &&
      entry.meaningConfirmed;
    if (!complete) {
      context.addIssue({
        code: "custom",
        message: "A recorded transaction needs a confirmed amount, direction and meaning",
      });
    }
  });
export type ManualTransactionEntry = z.infer<typeof manualTransactionEntrySchema>;

export const manualTransactionRouteSchema = z.strictObject({ id: z.uuid() });
export type ManualTransactionRoute = z.infer<typeof manualTransactionRouteSchema>;

export const manualTransactionWriteSchema = z.strictObject({
  /** 0 creates; otherwise the revision being replaced. */
  baseRevision: z.number().int().nonnegative(),
  entry: manualTransactionEntrySchema,
  /** A draft consumed by this write, removed in the same database transaction. */
  completingDraft: z
    .strictObject({ id: z.uuid(), revision: z.number().int().positive() })
    .optional(),
});
export type ManualTransactionWrite = z.infer<typeof manualTransactionWriteSchema>;

export const manualTransactionSchema = z.strictObject({
  id: z.uuid(),
  revision: z.number().int().positive(),
  createdAt: z.iso.datetime(),
  updatedAt: z.iso.datetime(),
  entry: manualTransactionEntrySchema,
  history: z.array(
    z.strictObject({ replacedAt: z.iso.datetime(), entry: manualTransactionEntrySchema }),
  ),
});
export type ManualTransaction = z.infer<typeof manualTransactionSchema>;

export const manualTransactionListQuerySchema = z.strictObject({
  cursor: z.uuid().optional(),
  limit: pageLimitSchema.optional(),
});
export type ManualTransactionListQuery = z.infer<typeof manualTransactionListQuerySchema>;

export const manualTransactionListSchema = z.strictObject({
  items: z.array(manualTransactionSchema),
  /** Pass back as `cursor` for the following page; null on the last one. */
  next: z.uuid().nullable(),
});
export type ManualTransactionList = z.infer<typeof manualTransactionListSchema>;
