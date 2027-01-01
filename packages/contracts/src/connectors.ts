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

export const connectorAuthorizationSchema = z.strictObject({
  authorizationUrl: z.url().max(4096),
  expiresAt: z.iso.datetime(),
});

const connectorOpaqueTokenSchema = z.string().regex(/^[A-Za-z0-9_-]{43}$/);

export const connectorGoogleCallbackQuerySchema = z.union([
  z.object({
    state: connectorOpaqueTokenSchema,
    code: z.string().min(1).max(2048),
    scope: z.string().max(1024).optional(),
    iss: z.url().max(2048).optional(),
    authuser: z.string().max(16).optional(),
    prompt: z.string().max(32).optional(),
    hd: z.string().max(253).optional(),
    session_state: z.string().max(2048).optional(),
  }),
  z.object({
    state: connectorOpaqueTokenSchema,
    error: z.string().min(1).max(64),
    error_description: z.string().max(1024).optional(),
    iss: z.url().max(2048).optional(),
    scope: z.string().max(1024).optional(),
  }),
]);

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
export type ConnectorAuthorization = z.infer<typeof connectorAuthorizationSchema>;
export type ConnectorGoogleCallbackQuery = z.infer<typeof connectorGoogleCallbackQuerySchema>;
export type SkillList = z.infer<typeof skillListSchema>;
