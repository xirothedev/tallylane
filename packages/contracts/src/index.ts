import { z } from "zod";

export const API_ROUTES = {
  cloudAutomationDraft: "/v1/me/cloud-ai/automation-draft",
  cloudAutomationProvider: "/v1/me/cloud-ai/provider",
  connectors: "/v1/me/connectors",
  connectorLink: "/v1/me/connectors/:id/link",
  connectorAuthorization: "/v1/me/connectors/:id/authorization",
  connectorRevoke: "/v1/me/connectors/:id/revoke",
  connectorGoogleCallback: "/v1/me/connectors/google/callback",
  skills: "/v1/me/skills",
  syncStatus: "/v1/me/sync",
  syncFeed: "/v1/me/sync/changes",
  syncRecord: "/v1/me/sync/records/:kind/:id",
  syncVersion: "/v1/me/sync/versions/:id",
  sepayConnections: "/v1/me/sepay/connections",
  sepayConnection: "/v1/me/sepay/connections/:id",
  sepayConnectionRotate: "/v1/me/sepay/connections/:id/rotate",
  sepayWebhook: "/v1/webhooks/sepay/:token",
  transactionsFeed: "/v1/me/transactions",
  transactionReview: "/v1/me/transactions/:id/review",
  accountData: "/v1/me/account-data",
  accountDataFeed: "/v1/me/account-data/changes",
  accountDataRecord: "/v1/me/account-data/:kind/:id",
  attachment: "/v1/me/attachments/:id",
  manualTransactions: "/v1/me/manual-transactions",
  manualTransaction: "/v1/me/manual-transactions/:id",
  bankHubStatus: "/v1/me/bank-hub/status",
  adminAuditEvents: "/v1/admin/audit-events",
  adminServiceStatus: "/v1/admin/service-status",
  adminIncidents: "/v1/admin/incidents",
  adminIncident: "/v1/admin/incidents/:id",
  adminRollout: "/v1/admin/rollout",
  clientCapabilities: "/v1/capabilities",
  diagnosticsBatch: "/v1/diagnostics/batches",
  diagnosticsAggregates: "/v1/admin/diagnostics/aggregates",
  health: "/health",
  ready: "/ready",
  challenge: "/v1/auth/challenges",
  exchange: "/v1/auth/exchange",
  refresh: "/v1/sessions/refresh",
  logout: "/v1/sessions/current",
  profile: "/v1/me",
  protectedChallenge: "/v1/me/auth/challenges",
  signInLinks: "/v1/me/sign-in-links",
  signInLink: "/v1/me/sign-in-links/:id",
  confirmLink: "/v1/me/sign-in-links/:id/confirm",
  unlink: "/v1/me/sign-in-methods/:id/unlink",
  prepareDeletion: "/v1/me/deletion-requests",
  confirmDeletion: "/v1/me/deletion-requests/:id/confirm",
  deletionStatus: "/v1/deletion-requests/:id",
  supportRequests: "/v1/me/support-requests",
  currentSupportRequest: "/v1/me/support-requests/current",
  supportVerification: "/v1/me/support-requests/:reference/verification",
  supportRequest: "/v1/me/support-requests/:reference",
  staffGoogleStart: "/v1/admin/auth/google",
  staffGoogleCallback: "/v1/admin/auth/google/callback",
  staffChallenge: "/v1/admin/auth/challenges",
  staffExchange: "/v1/admin/auth/exchange",
  staffLogout: "/v1/admin/sessions/current",
  staffSupportAccount: "/v1/admin/support-requests/:reference/account",
  staffSupportQueue: "/v1/admin/support-requests",
  staffSupportAssignment: "/v1/admin/support-requests/assignment",
  staffSupportDecision: "/v1/admin/support-requests/decision",
  staffSupportLookup: "/v1/admin/support-requests/lookup",
} as const;

export const healthSchema = z.strictObject({
  status: z.literal("ok"),
  service: z.literal("tallylane-api"),
});
export const readySchema = z.strictObject({ status: z.literal("ready") });
export const unavailableSchema = z.strictObject({ status: z.literal("unavailable") });
export type HealthResponse = z.infer<typeof healthSchema>;

export const providerSchema = z.enum(["apple", "google"]);
export const intentSchema = z.enum(["sign_in", "register"]);
export const opaqueTokenSchema = z.string().regex(/^[A-Za-z0-9_-]{43}$/);
export const challengeRequestSchema = z.strictObject({
  provider: providerSchema,
  intent: intentSchema,
});
export const challengeResponseSchema = z.strictObject({
  challengeId: z.uuid(),
  nonce: opaqueTokenSchema,
  expiresAt: z.iso.datetime(),
});
export const exchangeSchema = z.strictObject({
  challengeId: z.uuid(),
  proof: z.string().min(1).max(12_000),
});
export const refreshSchema = z.strictObject({ refreshToken: opaqueTokenSchema });
export const sessionSchema = z.strictObject({
  accessToken: opaqueTokenSchema,
  refreshToken: opaqueTokenSchema,
  accessExpiresAt: z.iso.datetime(),
  refreshExpiresAt: z.iso.datetime(),
});
export const profileSchema = z.strictObject({
  accountId: z.uuid(),
  signInMethods: z.array(
    z.strictObject({ id: z.uuid(), provider: providerSchema, original: z.boolean() }),
  ),
});
export const protectedIntentSchema = z.enum([
  "link_candidate",
  "link_confirm",
  "unlink",
  "deletion_confirm",
  "support_deletion_open",
  "support_deletion_confirm",
]);
const targetedIntentSchema = protectedIntentSchema.exclude(["link_candidate"]);
export const protectedChallengeSchema = z.union([
  z.strictObject({ intent: z.literal("link_candidate"), provider: providerSchema }),
  z.strictObject({ intent: targetedIntentSchema, provider: providerSchema, targetId: z.uuid() }),
]);
export const targetIdSchema = z.strictObject({ id: z.uuid() });
export const approvalSchema = exchangeSchema.extend({ approved: z.literal(true) });
export const linkStatusSchema = z.enum(["pending", "confirmed", "canceled", "expired", "conflict"]);
export const linkSchema = z.strictObject({
  id: z.uuid(),
  provider: providerSchema,
  status: linkStatusSchema,
  expiresAt: z.iso.datetime(),
});
export type ProtectedChallengeRequest = z.infer<typeof protectedChallengeSchema>;
export type ApprovalRequest = z.infer<typeof approvalSchema>;
export type LinkResponse = z.infer<typeof linkSchema>;

export const prepareDeletionSchema = z.strictObject({
  replace: z.literal(true).optional(),
  supportReference: z.uuid().optional(),
});
export const deletionPreparationSchema = z.strictObject({
  id: z.uuid(),
  receipt: opaqueTokenSchema,
  expiresAt: z.iso.datetime(),
});
export const deletionStatusSchema = z.strictObject({
  id: z.uuid(),
  status: z.enum(["awaiting_confirmation", "pending", "failed", "completed"]),
  steps: z.array(
    z.strictObject({
      kind: z.enum(["provider_access", "hosted_storage", "account_data"]),
      status: z.enum(["pending", "failed", "completed"]),
    }),
  ),
});
export type DeletionStatus = z.infer<typeof deletionStatusSchema>;
export type PrepareDeletionRequest = z.infer<typeof prepareDeletionSchema>;

export const supportReferenceSchema = z.strictObject({ reference: z.uuid() });
export const openSupportRequestSchema = approvalSchema.extend({
  originalUnavailable: z.literal(true),
});
export type OpenSupportRequest = z.infer<typeof openSupportRequestSchema>;
const supportCaseDates = z.strictObject({
  status: z.enum(["open", "canceled", "expired"]),
  openedAt: z.iso.datetime(),
  expiresAt: z.iso.datetime(),
  closedAt: z.iso.datetime().nullable(),
});
export const supportVerificationSchema = z.strictObject({
  status: z.enum(["awaiting_review", "verified", "denied", "expired", "closed"]),
  expiresAt: z.iso.datetime().nullable(),
});
export const supportRequestSchema = supportCaseDates.extend(supportReferenceSchema.shape);
export type SupportRequest = z.infer<typeof supportRequestSchema>;
export const staffGoogleCallbackQuerySchema = z.strictObject({
  state: z.uuid(),
  code: z.string().min(1).max(2048),
  scope: z.string().max(1024).optional(),
  authuser: z.string().max(16).optional(),
  prompt: z.string().max(32).optional(),
  hd: z.string().max(253).optional(),
});
export const staffChallengeRequestSchema = z.strictObject({});
export const staffTokenSchema = z.string().regex(/^staff_[A-Za-z0-9_-]{43}$/);
export const staffSessionSchema = z.strictObject({
  accessToken: staffTokenSchema,
  expiresAt: z.iso.datetime(),
});
export const staffSupportLookupSchema = supportReferenceSchema.extend({
  purpose: z.literal("handle_deletion_support"),
});
export const staffSupportAccountSchema = z.strictObject({
  reference: z.uuid(),
  state: z.literal("active"),
  methods: z.array(z.strictObject({ provider: providerSchema, original: z.boolean() })),
});
export const staffSupportQueueQuerySchema = z.strictObject({
  cursor: z.uuid().optional(),
  status: z.enum(["open", "closed"]).default("open"),
});
export const staffSupportQueueSchema = z.strictObject({
  items: z.array(supportRequestSchema),
  next: z.uuid().nullable(),
});
export type StaffSupportQueueQuery = z.infer<typeof staffSupportQueueQuerySchema>;
export const staffSupportDecisionSchema = z.discriminatedUnion("decision", [
  supportReferenceSchema.extend({
    decision: z.literal("verify"),
    reason: z.literal("eligible_secondary_proof"),
  }),
  supportReferenceSchema.extend({
    decision: z.literal("deny"),
    reason: z.literal("verification_not_satisfied"),
  }),
]);
export type StaffSupportDecision = z.infer<typeof staffSupportDecisionSchema>;
export const staffSupportCaseSchema = supportCaseDates.extend({ provider: providerSchema });
export type StaffSupportLookup = z.infer<typeof staffSupportLookupSchema>;
export type StaffSupportCase = z.infer<typeof staffSupportCaseSchema>;

export const errorCodeSchema = z.enum([
  "INVALID_REQUEST",
  "UNAUTHORIZED",
  "FORBIDDEN",
  "NOT_FOUND",
  "REGISTRATION_REQUIRED",
  "CONFLICT",
  "PAYLOAD_TOO_LARGE",
  "UNSUPPORTED_MEDIA_TYPE",
  "RATE_LIMITED",
  "UNAVAILABLE",
  "INTERNAL_ERROR",
  "QUOTA_EXCEEDED",
]);
export const apiErrorSchema = z.strictObject({
  code: errorCodeSchema,
  message: z.string().min(1),
  requestId: z.uuid(),
});

export type ChallengeRequest = z.infer<typeof challengeRequestSchema>;
export type ChallengeResponse = z.infer<typeof challengeResponseSchema>;
export type ExchangeRequest = z.infer<typeof exchangeSchema>;
export type RefreshRequest = z.infer<typeof refreshSchema>;
export type AppSessionResponse = z.infer<typeof sessionSchema>;
export type AppAccountProfile = z.infer<typeof profileSchema>;
export type ApiErrorCode = z.infer<typeof errorCodeSchema>;

export * from "./diagnostics.js";
export * from "./operations.js";
export * from "./hosted-sync.js";
export * from "./cloud-automation.js";
export * from "./sepay.js";
export * from "./account-data.js";
export * from "./attachments.js";
export * from "./manual-transactions.js";
export * from "./bank-hub.js";
export * from "./connectors.js";
