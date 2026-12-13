import { z } from "zod";

export const diagnosticReleaseSchema = z.enum(["preview", "stable"]);
export const diagnosticSurfaceSchema = z.enum([
  "startup",
  "navigation",
  "transactions",
  "import",
  "permissions",
  "model",
  "automation",
  "notifications",
  "sync",
  "session",
  "network",
  "rollout",
]);
export const diagnosticOutcomeSchema = z.enum(["success", "unavailable", "rejected", "failed"]);
export const diagnosticCounterSchema = z.strictObject({
  surface: diagnosticSurfaceSchema,
  outcome: diagnosticOutcomeSchema,
  count: z.int().min(1).max(20),
});
export const diagnosticsBatchSchema = z.strictObject({
  schemaVersion: z.literal(1),
  batchId: z.uuidv4(),
  day: z.iso.date(),
  release: diagnosticReleaseSchema,
  counters: z
    .array(diagnosticCounterSchema)
    .min(1)
    .max(16)
    .refine(
      (counters) =>
        new Set(counters.map(({ surface, outcome }) => `${surface}:${outcome}`)).size ===
        counters.length,
    ),
});
export const diagnosticsQuerySchema = z.strictObject({ day: z.iso.date() });
export const diagnosticsAcceptedSchema = z.strictObject({ accepted: z.literal(true) });
export const diagnosticsReportSchema = z.strictObject({
  day: z.iso.date(),
  state: z.enum(["available", "withheld", "empty"]),
  cells: z.array(
    z.strictObject({
      release: diagnosticReleaseSchema,
      surface: diagnosticSurfaceSchema,
      outcome: diagnosticOutcomeSchema,
      count: z.int().min(20),
      batches: z.int().min(20),
    }),
  ),
});

export type DiagnosticsBatch = z.infer<typeof diagnosticsBatchSchema>;
export type DiagnosticsQuery = z.infer<typeof diagnosticsQuerySchema>;
