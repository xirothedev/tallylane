import { z } from "zod";

export const syncKindSchema = z.enum(["transactions", "spending_accounts"]);
export const syncStatusSchema = z.strictObject({
  enabled: z.boolean(),
  revision: z.int().nonnegative(),
});
export const syncEnableSchema = z.strictObject({ approved: z.literal(true) });
export const syncChangeSchema = z.strictObject({
  id: z.uuid(),
  recordId: z.uuid(),
  kind: syncKindSchema,
  revision: z.int().positive(),
  state: z.enum(["current", "conflict", "deleted"]),
  resolves: z.uuid().optional(),
});
export const syncFeedSchema = z.strictObject({
  items: z.array(syncChangeSchema),
  next: z.int().nonnegative(),
});
export const syncRecordRouteSchema = z.strictObject({ kind: syncKindSchema, id: z.uuid() });
export const syncUploadHeadersSchema = z.object({
  "idempotency-key": z.uuidv4(),
  "x-resolve-conflict": z.uuid().optional(),
  "x-base-revision": z
    .string()
    .regex(/^(0|[1-9][0-9]{0,8})$/)
    .transform(Number),
});
export const syncFeedQuerySchema = z.strictObject({
  after: z
    .string()
    .regex(/^(0|[1-9][0-9]{0,8})$/)
    .transform(Number)
    .optional(),
});
export type SyncKind = z.infer<typeof syncKindSchema>;
