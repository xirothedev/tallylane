import { z } from "zod";

export const llmEnvironmentSchema = z.object({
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
  /** Company name shown in consent. Defaults to the endpoint host. */
  LLM_PROVIDER_NAME: z.string().trim().min(1).max(80).optional(),
});

export type LlmConfiguration = {
  provider: "subq";
  apiKey: string;
  model: string;
  baseUrl: string;
  disclosure: { name: string; host: string };
};

export function isLoopbackHttpUrl(url: URL) {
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
  LLM_PROVIDER_NAME?: string;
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
  return {
    provider: LLM_PROVIDER,
    apiKey: LLM_API_KEY,
    model: LLM_MODEL,
    baseUrl: LLM_BASE_URL,
    disclosure: { name: parsed.data.LLM_PROVIDER_NAME ?? url.host, host: url.host },
  };
}
