import { z } from "zod";

export const capabilitySchema = z.enum(["google_sign_in", "remote_diagnostics", "hosted_sync"]);
export const rolloutStateSchema = z.strictObject({
  capability: capabilitySchema,
  revision: z.int().nonnegative(),
  enabled: z.boolean(),
  expiresAt: z.iso.datetime().nullable(),
});
export const rolloutStatesSchema = z.array(rolloutStateSchema);
/** Public capability read: rollout state plus non-identifying AI availability. */
export const clientCapabilitiesSchema = z.strictObject({
  rollout: rolloutStatesSchema,
  cloudAutomation: z.strictObject({ available: z.boolean() }),
});
export const rolloutChangeSchema = z.strictObject({
  capability: capabilitySchema,
  revision: z.int().nonnegative(),
  key: z.uuidv4(),
  approved: z.literal(true),
  reason: z.enum(["release_validation", "incident_response", "restore_previous"]),
  command: z.discriminatedUnion("action", [
    z.strictObject({ action: z.literal("enable"), minutes: z.int().min(1).max(60) }),
    z.strictObject({ action: z.literal("pause") }),
    z.strictObject({ action: z.literal("restore"), revision: z.int().positive() }),
  ]),
});
export const serviceStatusSchema = z.strictObject({
  build: z.string(),
  environment: z.enum(["development", "test", "staging", "production"]),
  checkedAt: z.iso.datetime(),
  dependency: z.enum(["ready", "unavailable"]),
});
export const incidentQuerySchema = z.strictObject({
  cursor: z.uuid().optional(),
  status: z.enum(["investigating", "monitoring", "resolved"]).optional(),
});
export const incidentSchema = z.strictObject({
  id: z.uuid(),
  status: z.enum(["investigating", "monitoring", "resolved"]),
  dependency: z.enum(["api", "database", "identity", "diagnostics", "sync"]),
  openedAt: z.iso.datetime(),
  updatedAt: z.iso.datetime(),
});
export const incidentsSchema = z.strictObject({
  items: z.array(incidentSchema),
  next: z.uuid().nullable(),
});

export type RolloutChange = z.infer<typeof rolloutChangeSchema>;
export type IncidentQuery = z.infer<typeof incidentQuerySchema>;

export const auditQuerySchema = z.strictObject({
  domain: z.enum(["support", "operations"]),
  cursor: z.uuid().optional(),
});
export const auditEventsSchema = z.strictObject({
  items: z.array(
    z.strictObject({
      id: z.uuid(),
      actor: z.uuid(),
      action: z.string(),
      target: z.string(),
      reason: z.string(),
      outcome: z.string(),
      occurredAt: z.iso.datetime(),
    }),
  ),
  next: z.uuid().nullable(),
});
export type AuditQuery = z.infer<typeof auditQuerySchema>;
