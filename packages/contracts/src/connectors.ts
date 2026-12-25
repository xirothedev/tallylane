import { z } from "zod";

export const connectorIdSchema = z.enum(["google-drive", "google-calendar", "context7"]);
export const connectorKindSchema = z.enum(["google", "mcp"]);
export const connectorStatusSchema = z.enum(["unlinked", "unavailable", "linked"]);

export const connectorTargetSchema = z.strictObject({ id: connectorIdSchema });

export const connectorLinkSchema = z.strictObject({
  id: connectorIdSchema,
  kind: connectorKindSchema,
  status: connectorStatusSchema,
  scopes: z.array(z.string().min(1).max(80)).max(8),
});

export const connectorListSchema = z.strictObject({
  connectors: z.array(connectorLinkSchema).max(8),
});

export const connectorConsentSchema = z.strictObject({
  approved: z.literal(true),
  disclosure: z.literal("connector-link-v1"),
});

export const skillSchema = z.strictObject({
  id: z.string().regex(/^[a-z0-9-]{1,40}$/),
  connectorId: connectorIdSchema,
  title: z.string().min(1).max(80),
});

export const skillListSchema = z.strictObject({
  skills: z.array(skillSchema).max(16),
});

export type ConnectorId = z.infer<typeof connectorIdSchema>;
export type ConnectorLink = z.infer<typeof connectorLinkSchema>;
export type ConnectorList = z.infer<typeof connectorListSchema>;
export type ConnectorConsent = z.infer<typeof connectorConsentSchema>;
export type SkillList = z.infer<typeof skillListSchema>;
