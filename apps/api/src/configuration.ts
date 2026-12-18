import { X509Certificate } from "node:crypto";
import { z } from "zod";

const llmEnvironmentSchema = z.object({
  LLM_PROVIDER: z.enum(["subq"]).optional(),
  LLM_API_KEY: z
    .string()
    .trim()
    .min(1)
    .max(512)
    .regex(/^[!-~]+$/)
    .optional(),
  LLM_MODEL: z
    .string()
    .trim()
    .min(1)
    .max(120)
    .regex(/^[a-zA-Z0-9][a-zA-Z0-9._:-]*$/)
    .optional(),
  LLM_BASE_URL: z.url().optional(),
});

const environmentSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).optional(),
  API_ENV: z.enum(["development", "test", "staging", "production"]).optional(),
  VERCEL_ENV: z.enum(["development", "preview", "production"]).optional(),
  ...llmEnvironmentSchema.shape,
  SYNC_S3_ENDPOINT: z.url().optional(),
  SYNC_S3_BUCKET: z
    .string()
    .min(3)
    .max(63)
    .regex(/^[a-z0-9][a-z0-9-]+[a-z0-9]$/)
    .optional(),
  SYNC_S3_ACCESS_KEY: z.string().min(1).max(256).optional(),
  SYNC_S3_SECRET_KEY: z.string().min(1).max(256).optional(),
  MAINTENANCE_SERVICE_SECRET: z
    .string()
    .min(32)
    .max(256)
    .regex(/^[!-~]+$/)
    .optional(),
  DIAGNOSTICS_WORKER_URL: z.url().optional(),
  DIAGNOSTICS_SERVICE_SECRET: z
    .string()
    .min(32)
    .max(256)
    .regex(/^[!-~]+$/)
    .optional(),
  API_BUILD: z
    .string()
    .max(80)
    .regex(/^[a-zA-Z0-9._-]+$/)
    .default("development"),
  ROLLOUT_ALLOWED: z
    .string()
    .regex(
      /^(?:(?:google_sign_in|remote_diagnostics|hosted_sync)(?:,(?:google_sign_in|remote_diagnostics|hosted_sync))*)?$/,
    )
    .default(""),
  DATABASE_CA_PEM: z.string().min(1).max(16_384).optional(),
  DATABASE_URL: z.url({ protocol: /^postgres(?:ql)?$/ }),
  DELETION_RECOVERY_MODE: z.enum(["restore"]).optional(),
  DELETION_RECOVERY_DIGEST: z
    .string()
    .regex(/^[a-f0-9]{64}$/)
    .optional(),
  GOOGLE_CLIENT_ID: z
    .string()
    .max(255)
    .regex(/^[a-zA-Z0-9-]+\.apps\.googleusercontent\.com$/)
    .optional(),
  GOOGLE_IOS_CLIENT_ID: z
    .string()
    .max(255)
    .regex(/^[a-zA-Z0-9-]+\.apps\.googleusercontent\.com$/)
    .optional(),
  STAFF_GOOGLE_CLIENT_ID: z
    .string()
    .max(255)
    .regex(/^[a-zA-Z0-9-]+\.apps\.googleusercontent\.com$/)
    .optional(),
  STAFF_GOOGLE_CLIENT_SECRET: z.string().min(1).max(256).optional(),
  STAFF_GOOGLE_CALLBACK_URL: z.url().optional(),
  STAFF_GOOGLE_TEST_ORIGIN: z.url().optional(),
  GOOGLE_TEST_JWKS_URL: z.url().optional(),
  APPLE_EMULATOR_CLIENT_ID: z.string().min(1).max(255).optional(),
  APPLE_EMULATOR_ISSUER: z.url().optional(),
  APPLE_EMULATOR_JWKS_URL: z.url().optional(),
  PORT: z.coerce.number().int().min(0).max(65535).default(3000),
  SWAGGER_ACCESS_SECRET: z
    .string()
    .min(32)
    .max(256)
    .regex(/^[!-~]+$/)
    .optional(),
  SYNTHETIC_PROOF_SECRET: z.string().min(32).max(256).optional(),
  SYNTHETIC_STAFF_PROOF_SECRET: z.string().min(32).max(256).optional(),
  CHALLENGE_TTL_SECONDS: z.coerce.number().int().min(1).max(600).default(120),
  ACCESS_TTL_SECONDS: z.coerce.number().int().min(1).max(3600).default(600),
  REFRESH_TTL_SECONDS: z.coerce.number().int().min(1).max(7_776_000).default(2_592_000),
});

export const API_CONFIGURATION = Symbol("API_CONFIGURATION");
export const API_CLOCK = Symbol("API_CLOCK");
export type ApiClock = () => Date;
export type ApiConfiguration = ReturnType<typeof readConfiguration>;

export type LlmConfiguration = {
  provider: "subq";
  apiKey: string;
  model: string;
  baseUrl: string;
};

function isLoopbackHttpUrl(url: URL) {
  return (
    url.protocol === "http:" &&
    ["127.0.0.1", "localhost", "[::1]"].includes(url.hostname) &&
    !url.username &&
    !url.password
  );
}

/** Reads the optional LLM settings as one complete group, with a secure endpoint. */
export function readLlmConfiguration(environment: {
  LLM_PROVIDER?: string;
  LLM_API_KEY?: string;
  LLM_MODEL?: string;
  LLM_BASE_URL?: string;
}): LlmConfiguration | undefined {
  const parsed = llmEnvironmentSchema.safeParse(environment);
  if (!parsed.success) throw new Error("Invalid LLM configuration");
  const { LLM_PROVIDER, LLM_API_KEY, LLM_MODEL, LLM_BASE_URL } = parsed.data;
  if (!LLM_PROVIDER && !LLM_API_KEY && !LLM_MODEL && !LLM_BASE_URL) return undefined;
  if (!LLM_PROVIDER || !LLM_API_KEY || !LLM_MODEL || !LLM_BASE_URL) {
    throw new Error(
      "LLM inference requires LLM_PROVIDER, LLM_API_KEY, LLM_MODEL, and LLM_BASE_URL",
    );
  }
  const url = new URL(LLM_BASE_URL);
  if (
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    (url.protocol !== "https:" && !isLoopbackHttpUrl(url))
  ) {
    throw new Error("LLM endpoint requires an HTTPS URL or a loopback test URL");
  }
  return { provider: LLM_PROVIDER, apiKey: LLM_API_KEY, model: LLM_MODEL, baseUrl: LLM_BASE_URL };
}

export function readConfiguration(environment: NodeJS.ProcessEnv) {
  const parsed = environmentSchema.safeParse(environment);
  if (!parsed.success) {
    throw new Error("Invalid API configuration");
  }
  const { VERCEL_ENV: vercelEnvironment, ...values } = parsed.data;
  const deployedEnvironment =
    vercelEnvironment === "production"
      ? "production"
      : vercelEnvironment === "preview"
        ? "staging"
        : undefined;
  if (deployedEnvironment && values.API_ENV && values.API_ENV !== deployedEnvironment) {
    throw new Error("API environment does not match the Vercel deployment target");
  }
  const config = { ...values, API_ENV: deployedEnvironment ?? values.API_ENV ?? "development" };
  if (config.DATABASE_CA_PEM) {
    const url = new URL(config.DATABASE_URL);
    if (
      ["ssl", "sslmode", "sslcert", "sslrootcert", "sslkey"].some((name) =>
        url.searchParams.has(name),
      )
    ) {
      throw new Error("Database CA configuration cannot be combined with URL TLS options");
    }
    try {
      if (!new X509Certificate(config.DATABASE_CA_PEM).ca)
        throw new Error("Expected a CA certificate");
    } catch {
      throw new Error("Invalid database CA certificate");
    }
  }

  const local =
    config.NODE_ENV !== "production" &&
    (config.API_ENV === "development" || config.API_ENV === "test");
  if (
    (config.DELETION_RECOVERY_MODE || config.DELETION_RECOVERY_DIGEST) &&
    !config.SYNTHETIC_PROOF_SECRET
  ) {
    throw new Error("Deletion recovery requires a local synthetic environment");
  }
  const syntheticAuth = !!(config.SYNTHETIC_PROOF_SECRET || config.SYNTHETIC_STAFF_PROOF_SECRET);
  const llm = readLlmConfiguration(config);
  if (llm && (!local || config.API_ENV !== "test" || !config.SYNTHETIC_PROOF_SECRET)) {
    throw new Error("LLM inference requires an explicitly configured local synthetic App session");
  }
  if (!local && syntheticAuth) {
    throw new Error("Synthetic authentication requires a local environment");
  }
  if (
    syntheticAuth &&
    !["127.0.0.1", "localhost", "[::1]"].includes(new URL(config.DATABASE_URL).hostname)
  ) {
    throw new Error("Synthetic authentication requires loopback PostgreSQL");
  }
  if (
    config.SYNTHETIC_STAFF_PROOF_SECRET &&
    config.SYNTHETIC_STAFF_PROOF_SECRET === config.SYNTHETIC_PROOF_SECRET
  ) {
    throw new Error("Synthetic staff authentication requires a separate proof secret");
  }
  if (
    config.GOOGLE_IOS_CLIENT_ID &&
    (!config.GOOGLE_CLIENT_ID || config.GOOGLE_IOS_CLIENT_ID === config.STAFF_GOOGLE_CLIENT_ID)
  )
    throw new Error("The Google iOS presenter requires a separate App authentication audience");
  const loopbackTestUrl = (value: string) =>
    local && config.API_ENV === "test" && isLoopbackHttpUrl(new URL(value));
  if (
    config.GOOGLE_TEST_JWKS_URL &&
    (!config.GOOGLE_CLIENT_ID || !loopbackTestUrl(config.GOOGLE_TEST_JWKS_URL))
  ) {
    throw new Error("Google test keys require a local loopback test environment");
  }
  if (
    (config.APPLE_EMULATOR_CLIENT_ID ||
      config.APPLE_EMULATOR_ISSUER ||
      config.APPLE_EMULATOR_JWKS_URL) &&
    (!config.APPLE_EMULATOR_CLIENT_ID ||
      !config.APPLE_EMULATOR_ISSUER ||
      !config.APPLE_EMULATOR_JWKS_URL ||
      !loopbackTestUrl(config.APPLE_EMULATOR_ISSUER) ||
      !loopbackTestUrl(config.APPLE_EMULATOR_JWKS_URL) ||
      new URL(config.APPLE_EMULATOR_ISSUER).port !== new URL(config.APPLE_EMULATOR_JWKS_URL).port)
  ) {
    throw new Error("Apple emulator requires matching loopback endpoints in a test environment");
  }
  if (
    (config.GOOGLE_CLIENT_ID || config.APPLE_EMULATOR_CLIENT_ID) &&
    config.SYNTHETIC_PROOF_SECRET
  ) {
    throw new Error("Provider and synthetic App authentication require separate environments");
  }
  if (
    config.STAFF_GOOGLE_CLIENT_ID ||
    config.STAFF_GOOGLE_CLIENT_SECRET ||
    config.STAFF_GOOGLE_CALLBACK_URL
  ) {
    const callback = config.STAFF_GOOGLE_CALLBACK_URL && new URL(config.STAFF_GOOGLE_CALLBACK_URL);
    const validOrigin =
      callback &&
      (callback.protocol === "https:" ||
        (local &&
          callback.protocol === "http:" &&
          ["127.0.0.1", "localhost", "[::1]"].includes(callback.hostname)));
    if (
      !config.STAFF_GOOGLE_CLIENT_ID ||
      !config.STAFF_GOOGLE_CLIENT_SECRET ||
      !callback ||
      !validOrigin ||
      callback.username ||
      callback.password ||
      callback.search ||
      callback.hash ||
      callback.pathname !== "/v1/admin/auth/google/callback" ||
      config.GOOGLE_CLIENT_ID === config.STAFF_GOOGLE_CLIENT_ID ||
      config.SYNTHETIC_STAFF_PROOF_SECRET
    ) {
      throw new Error(
        "Staff OAuth requires a separate client and an environment-specific callback",
      );
    }
  }
  if (
    config.STAFF_GOOGLE_TEST_ORIGIN &&
    (!config.STAFF_GOOGLE_CLIENT_ID ||
      !loopbackTestUrl(config.STAFF_GOOGLE_TEST_ORIGIN) ||
      new URL(config.STAFF_GOOGLE_TEST_ORIGIN).origin !==
        config.STAFF_GOOGLE_TEST_ORIGIN.replace(/\/$/, ""))
  )
    throw new Error("Staff Google test transport requires a loopback test origin");
  if (
    config.SYNC_S3_ENDPOINT ||
    config.SYNC_S3_BUCKET ||
    config.SYNC_S3_ACCESS_KEY ||
    config.SYNC_S3_SECRET_KEY
  ) {
    if (
      !config.SYNC_S3_ENDPOINT ||
      !loopbackTestUrl(config.SYNC_S3_ENDPOINT) ||
      !config.SYNTHETIC_PROOF_SECRET ||
      !config.SYNC_S3_BUCKET ||
      !config.SYNC_S3_ACCESS_KEY ||
      !config.SYNC_S3_SECRET_KEY
    ) {
      throw new Error("Hosted sync currently requires an isolated loopback S3 test fixture");
    }
  }
  if (config.DIAGNOSTICS_WORKER_URL || config.DIAGNOSTICS_SERVICE_SECRET) {
    const url = config.DIAGNOSTICS_WORKER_URL && new URL(config.DIAGNOSTICS_WORKER_URL);
    if (
      !url ||
      !config.DIAGNOSTICS_SERVICE_SECRET ||
      url.username ||
      url.password ||
      url.search ||
      url.hash ||
      url.pathname !== "/" ||
      (url.protocol !== "https:" && !loopbackTestUrl(url.href))
    ) {
      throw new Error("Diagnostics requires a dedicated HTTPS Worker origin and service secret");
    }
  }
  if (
    config.API_ENV === "production" &&
    (config.GOOGLE_CLIENT_ID || config.STAFF_GOOGLE_CLIENT_ID)
  ) {
    throw new Error("Google provider authentication awaits production acceptance");
  }
  if (config.SWAGGER_ACCESS_SECRET && config.API_ENV === "production") {
    throw new Error("Interactive Swagger requires a non-production environment");
  }
  if (config.PORT === 0 && !local) {
    throw new Error("An explicit port is required outside local environments");
  }
  if (config.ACCESS_TTL_SECONDS > config.REFRESH_TTL_SECONDS) {
    throw new Error("Invalid session lifetimes");
  }
  return { ...config, local, llm };
}
