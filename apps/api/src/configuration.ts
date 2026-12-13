import { z } from "zod";

const environmentSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).optional(),
  API_ENV: z.enum(["development", "test", "staging", "production"]).default("development"),
  DATABASE_URL: z.url({ protocol: /^postgres(?:ql)?$/ }),
  DELETION_RECOVERY_MODE: z.enum(["restore"]).optional(),
  DELETION_RECOVERY_DIGEST: z
    .string()
    .regex(/^[a-f0-9]{64}$/)
    .optional(),
  PORT: z.coerce.number().int().min(0).max(65535).default(3000),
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
    throw new Error("Invalid API configuration");
  }
  const config = parsed.data;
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
  if (config.PORT === 0 && !local) {
    throw new Error("An explicit port is required outside local environments");
  }
  if (config.ACCESS_TTL_SECONDS > config.REFRESH_TTL_SECONDS) {
    throw new Error("Invalid session lifetimes");
  }
  return { ...config, local };
}
