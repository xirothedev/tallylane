import { z } from "zod";

export const API_ROUTES = {
  health: "/health",
  ready: "/ready",
  challenge: "/v1/auth/challenges",
  exchange: "/v1/auth/exchange",
  refresh: "/v1/sessions/refresh",
  logout: "/v1/sessions/current",
  profile: "/v1/me",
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
export const challengeRequestSchema = z.strictObject({
  provider: providerSchema,
  intent: intentSchema,
});
export const challengeResponseSchema = z.strictObject({
  challengeId: z.uuid(),
  nonce: z.string().regex(/^[A-Za-z0-9_-]{43}$/),
  expiresAt: z.iso.datetime(),
});
export const exchangeSchema = z.strictObject({
  challengeId: z.uuid(),
  proof: z.string().min(1).max(12_000),
});
export const opaqueTokenSchema = z.string().regex(/^[A-Za-z0-9_-]{43}$/);
export const refreshSchema = z.strictObject({ refreshToken: opaqueTokenSchema });
export const sessionSchema = z.strictObject({
  accessToken: opaqueTokenSchema,
  refreshToken: opaqueTokenSchema,
  accessExpiresAt: z.iso.datetime(),
  refreshExpiresAt: z.iso.datetime(),
});
export const profileSchema = z.strictObject({
  accountId: z.uuid(),
  signInMethods: z.array(z.strictObject({ provider: providerSchema, original: z.boolean() })),
});
export const errorCodeSchema = z.enum([
  "INVALID_REQUEST",
  "UNAUTHORIZED",
  "NOT_FOUND",
  "REGISTRATION_REQUIRED",
  "PAYLOAD_TOO_LARGE",
  "UNSUPPORTED_MEDIA_TYPE",
  "RATE_LIMITED",
  "UNAVAILABLE",
  "INTERNAL_ERROR",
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
