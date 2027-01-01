import { X509Certificate } from "node:crypto";
import { z } from "zod";
import {
  isLoopbackHttpUrl,
  llmEnvironmentSchema,
  readLlmConfiguration,
} from "./llm-configuration.js";
import { hasOriginAuthority, isLoopbackHostname, isOriginUrl } from "./http/origin.js";
import { parseTrustedProxies } from "./http/trusted-proxies.js";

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
    .regex(/^(?:(?:remote_diagnostics|hosted_sync)(?:,(?:remote_diagnostics|hosted_sync))*)?$/)
    .default(""),
  API_PUBLIC_URL: z.url().optional(),
  TRUSTED_PROXIES: z.string().max(1_024).default(""),
  BANK_HUB_ENABLED: z.enum(["true", "false"]).default("false"),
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
  GOOGLE_CONNECTOR_CLIENT_ID: z
    .string()
    .max(255)
    .regex(/^[a-zA-Z0-9-]+\.apps\.googleusercontent\.com$/)
    .optional(),
  GOOGLE_CONNECTOR_CLIENT_SECRET: z.string().min(1).max(256).optional(),
  GOOGLE_CONNECTOR_CALLBACK_URL: z.url().optional(),
  CONTEXT7_CONNECTOR_API_KEY: z.string().min(1).max(256).optional(),
  CONNECTOR_LINK_STORE: z.string().min(1).max(1024).optional(),
  CONNECTOR_TOKEN_STORE: z.string().min(1).max(1024).optional(),
  CONNECTOR_TOKEN_ENCRYPTION_KEY: z
    .string()
    .regex(/^[a-f0-9]{64}$/)
    .optional(),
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

export function readConfiguration(environment: NodeJS.ProcessEnv) {
  const parsed = environmentSchema.safeParse(environment);
  if (!parsed.success) {
    // Names only: the values may be secrets.
    const fields = [...new Set(parsed.error.issues.map((issue) => issue.path.join(".")))];
    throw new Error(`Invalid API configuration: ${fields.join(", ")}`);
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
  if (config.API_PUBLIC_URL) {
    const publicUrl = new URL(config.API_PUBLIC_URL);
    const loopback = isLoopbackHostname(publicUrl.hostname);
    if (
      !isOriginUrl(publicUrl) ||
      (publicUrl.protocol !== "https:" && !(local && loopback && publicUrl.protocol === "http:"))
    ) {
      throw new Error("API_PUBLIC_URL must be an HTTPS origin, or loopback HTTP locally");
    }
  }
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
  if (syntheticAuth && !isLoopbackHostname(new URL(config.DATABASE_URL).hostname)) {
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
        (local && callback.protocol === "http:" && isLoopbackHostname(callback.hostname)));
    if (
      !config.STAFF_GOOGLE_CLIENT_ID ||
      !config.STAFF_GOOGLE_CLIENT_SECRET ||
      !callback ||
      !validOrigin ||
      !hasOriginAuthority(callback) ||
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
  const googleConnector =
    !!config.GOOGLE_CONNECTOR_CLIENT_ID ||
    !!config.GOOGLE_CONNECTOR_CLIENT_SECRET ||
    !!config.GOOGLE_CONNECTOR_CALLBACK_URL;
  if (googleConnector) {
    const callback =
      config.GOOGLE_CONNECTOR_CALLBACK_URL && new URL(config.GOOGLE_CONNECTOR_CALLBACK_URL);
    const validCallback =
      callback &&
      (callback.protocol === "https:" ||
        (local &&
          callback.protocol === "http:" &&
          ["127.0.0.1", "localhost", "[::1]"].includes(callback.hostname)));
    if (
      !config.GOOGLE_CONNECTOR_CLIENT_ID ||
      !config.GOOGLE_CONNECTOR_CLIENT_SECRET ||
      !callback ||
      !validCallback ||
      callback.username ||
      callback.password ||
      callback.search ||
      callback.hash ||
      callback.pathname !== "/v1/me/connectors/google/callback" ||
      config.GOOGLE_CONNECTOR_CLIENT_ID === config.GOOGLE_CLIENT_ID ||
      config.GOOGLE_CONNECTOR_CLIENT_ID === config.STAFF_GOOGLE_CLIENT_ID ||
      (config.STAFF_GOOGLE_CLIENT_SECRET &&
        config.GOOGLE_CONNECTOR_CLIENT_SECRET === config.STAFF_GOOGLE_CLIENT_SECRET)
    ) {
      throw new Error(
        "Google connector OAuth requires a separate client and an environment-specific callback",
      );
    }
  }
  const connectorConfigured = googleConnector || !!config.CONTEXT7_CONNECTOR_API_KEY;
  if (!!config.CONNECTOR_TOKEN_STORE !== !!config.CONNECTOR_TOKEN_ENCRYPTION_KEY) {
    throw new Error("Connector token storage requires both a store path and an encryption key");
  }
  if (
    connectorConfigured &&
    (!config.CONNECTOR_LINK_STORE ||
      !config.CONNECTOR_TOKEN_STORE ||
      !config.CONNECTOR_TOKEN_ENCRYPTION_KEY)
  ) {
    throw new Error(
      "Configured connectors require encrypted token storage and a durable link store",
    );
  }
  if (config.CONNECTOR_LINK_STORE && config.CONNECTOR_LINK_STORE === config.CONNECTOR_TOKEN_STORE) {
    throw new Error("Connector links and encrypted credentials require separate stores");
  }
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
      !isOriginUrl(url) ||
      (url.protocol !== "https:" && !loopbackTestUrl(url.href))
    ) {
      throw new Error("Diagnostics requires a dedicated HTTPS Worker origin and service secret");
    }
  }
  // Sign-in is required to use Tallylane, so a production API never starts without it.
  if (config.API_ENV === "production") {
    const missing = (
      [
        "GOOGLE_CLIENT_ID",
        "GOOGLE_IOS_CLIENT_ID",
        "STAFF_GOOGLE_CLIENT_ID",
        "STAFF_GOOGLE_CLIENT_SECRET",
        "STAFF_GOOGLE_CALLBACK_URL",
      ] as const
    ).filter((name) => !config[name]);
    if (missing.length) {
      throw new Error(
        `Google sign-in configuration is required in production: ${missing.join(", ")}`,
      );
    }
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
  if (!config.API_PUBLIC_URL && !local) {
    throw new Error("API_PUBLIC_URL is required outside local environments");
  }
  return {
    ...config,
    local,
    llm,
    behindVercel: deployedEnvironment !== undefined,
    trustedProxies: parseTrustedProxies(config.TRUSTED_PROXIES),
  };
}
