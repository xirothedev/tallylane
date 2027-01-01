import { z } from "zod";
import { isStorable, unstorableMessage } from "./text.js";

export const accountDataTypeSchema = z.enum([
  "work",
  "inbox",
  "chat",
  "automation",
  "memory",
  "artifact",
]);
export type AccountDataType = z.infer<typeof accountDataTypeSchema>;

export const accountDataPayloadSchema = z.record(z.string(), z.json());
export type AccountDataPayload = z.infer<typeof accountDataPayloadSchema>;
const accountDataInputPayloadSchema = accountDataPayloadSchema.refine(
  isStorable,
  unstorableMessage,
);

export const accountDataRecordSchema = z.strictObject({
  id: z.uuid(),
  kind: accountDataTypeSchema,
  revision: z.int().positive(),
  payload: accountDataPayloadSchema,
  createdAt: z.iso.datetime(),
  updatedAt: z.iso.datetime(),
  deletedAt: z.iso.datetime().nullable(),
});
export type AccountDataRecord = z.infer<typeof accountDataRecordSchema>;

export const accountDataRecordListSchema = z.strictObject({
  records: z.array(accountDataRecordSchema),
  /** Pass back as `cursor` for the following page; null on the last one. */
  next: z.uuid().nullable(),
});

export const pageLimitSchema = z
  .string()
  .regex(/^(?:[1-9][0-9]?|100)$/)
  .transform(Number);

const maxInt64 = 9_223_372_036_854_775_807n;
export const accountDataCursorSchema = z
  .string()
  .regex(/^(0|[1-9][0-9]{0,18})$/)
  .refine(
    (value) => !/^[0-9]+$/.test(value) || BigInt(value) <= maxInt64,
    "Cursor is out of range",
  );

export const accountDataFeedQuerySchema = z.strictObject({
  cursor: accountDataCursorSchema.optional(),
  kind: accountDataTypeSchema.optional(),
  limit: pageLimitSchema.optional(),
});
export type AccountDataFeedQuery = z.infer<typeof accountDataFeedQuerySchema>;

export const accountDataListQuerySchema = z.strictObject({
  kind: accountDataTypeSchema.optional(),
  cursor: z.uuid().optional(),
  limit: pageLimitSchema.optional(),
});
export type AccountDataListQuery = z.infer<typeof accountDataListQuerySchema>;

export const accountDataChangeSchema = z.strictObject({
  seq: accountDataCursorSchema,
  record: accountDataRecordSchema,
});
export type AccountDataChange = z.infer<typeof accountDataChangeSchema>;

export const accountDataFeedSchema = z.strictObject({
  changes: z.array(accountDataChangeSchema),
  next: accountDataCursorSchema.nullable(),
  /** True while more changes follow `next`. A page can end early to stay small. */
  hasMore: z.boolean(),
});
export type AccountDataFeed = z.infer<typeof accountDataFeedSchema>;

export const accountDataCreateSchema = z.strictObject({
  kind: accountDataTypeSchema,
  payload: accountDataInputPayloadSchema,
});
export type AccountDataCreate = z.infer<typeof accountDataCreateSchema>;

export const accountDataUpdateSchema = z.strictObject({
  baseRevision: z.int().positive(),
  payload: accountDataInputPayloadSchema,
});
export type AccountDataUpdate = z.infer<typeof accountDataUpdateSchema>;

export const accountDataRecordRouteSchema = z.strictObject({
  kind: accountDataTypeSchema,
  id: z.uuid(),
});
export type AccountDataRecordRoute = z.infer<typeof accountDataRecordRouteSchema>;
export const accountDataBaseRevisionSchema = z
  .string()
  .regex(/^[1-9][0-9]{0,8}$/)
  .transform(Number);
export const accountDataDeleteHeadersSchema = z.object({
  "x-base-revision": accountDataBaseRevisionSchema,
});
