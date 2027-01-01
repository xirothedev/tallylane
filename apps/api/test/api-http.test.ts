import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { createApi } from "../src/bootstrap.js";
import { readConfiguration } from "../src/configuration.js";
import { sepayWebhookUrl } from "../src/sepay/sepay-connections.service.js";
import { ConnectorLinks } from "../src/connectors/connector-links.js";
import { ServingState } from "../src/http/serving-state.js";
import { apiErrorSchema } from "@tallylane/contracts";

const DATABASE_URL = "postgresql://synthetic:synthetic@127.0.0.1:1/tallylane_test";

describe("API HTTP contract", () => {
  let app: Awaited<ReturnType<typeof createApi>> | undefined;
  let base: string;

  beforeAll(async () => {
    app = await createApi({
      API_ENV: "test",
      DATABASE_URL,
      SYNTHETIC_PROOF_SECRET: "synthetic-probe-secret-not-used-outside-tests",
    });
    await app.listen(0, "127.0.0.1");
    base = await app.getUrl();
  });
  afterAll(async () => app?.close());

  function challenge(body: string, contentType = "application/json") {
    return fetch(new URL("/v1/auth/challenges", base), {
      method: "POST",
      headers: { "Content-Type": contentType },
      body,
    });
  }

  it("keeps liveness compatible independently of PostgreSQL", async () => {
    const response = await fetch(new URL("/health", base));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "ok", service: "tallylane-api" });
    const readiness = await fetch(new URL("/ready", base));
    expect(readiness.status).toBe(503);
    expect(await readiness.json()).toEqual({ status: "unavailable" });
  });

  it.each([
    ['{"provider":null,"intent":"register"}', "application/json", 400, "INVALID_REQUEST"],
    [
      '{"provider":"apple","intent":"register","unexpected":"sample-secret"}',
      "application/json",
      400,
      "INVALID_REQUEST",
    ],
    ['{"provider":sample-secret', "application/json", 400, "INVALID_REQUEST"],
    ["sample-secret".repeat(2_000), "application/json", 413, "PAYLOAD_TOO_LARGE"],
    ["sample-secret", "text/plain", 415, "UNSUPPORTED_MEDIA_TYPE"],
  ])("returns a safe error for invalid body %#", async (body, type, status, code) => {
    const response = await challenge(body, type);
    expect(response.status).toBe(status);
    const text = await response.text();
    expect(text).not.toContain("sample-secret");
    expect(apiErrorSchema.parse(JSON.parse(text)).code).toBe(code);
  });

  it("requires an active App session for profile and supplies a credential challenge", async () => {
    const response = await fetch(new URL("/v1/me", base));
    expect(response.status).toBe(401);
    expect(response.headers.get("www-authenticate")).toBe("Bearer");
  });

  it("requires an App session before listing connectors or skills", async () => {
    for (const path of ["/v1/me/connectors", "/v1/me/skills"]) {
      const response = await fetch(new URL(path, base));
      expect(response.status).toBe(401);
      expect(apiErrorSchema.parse(await response.json()).code).toBe("UNAUTHORIZED");
    }
  });

  it("returns Google connector callback failures to the app scheme", async () => {
    const failed = "tallylane://connector/callback?status=failed";
    for (const path of [
      "/v1/me/connectors/google/callback",
      "/v1/me/connectors/google/callback?state=short&code=abc",
      `/v1/me/connectors/google/callback?state=${"a".repeat(43)}&error=access_denied`,
      `/v1/me/connectors/google/callback?state=${"a".repeat(43)}&code=provider-code`,
    ]) {
      const response = await fetch(new URL(path, base), { redirect: "manual" });
      expect(response.status).toBe(302);
      expect(response.headers.get("location")).toBe(failed);
      expect(response.headers.get("cache-control")).toBe("no-store");
    }
  });

  it("returns Google connector callback unavailability to the app scheme", async () => {
    const serving = app?.get(ServingState);
    expect(serving).toBeDefined();
    serving!.acceptingRequests = false;
    try {
      const response = await fetch(
        new URL(
          `/v1/me/connectors/google/callback?state=${"a".repeat(43)}&code=provider-code`,
          base,
        ),
        { redirect: "manual" },
      );
      expect(response.status).toBe(302);
      expect(response.headers.get("location")).toBe("tallylane://connector/callback?status=failed");
      expect(response.headers.get("cache-control")).toBe("no-store");
      const blocked = await fetch(new URL("/v1/me", base));
      expect(blocked.status).toBe(503);
    } finally {
      serving!.acceptingRequests = true;
    }
  });

  it("returns unexpected Google connector callback failures to the app scheme", async () => {
    const links = app?.get(ConnectorLinks);
    expect(links).toBeDefined();
    const log = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const complete = vi
      .spyOn(links!, "completeAuthorization")
      .mockRejectedValue(new Error("token store write failed"));
    try {
      const response = await fetch(
        new URL(
          `/v1/me/connectors/google/callback?state=${"a".repeat(43)}&code=provider-code`,
          base,
        ),
        { redirect: "manual" },
      );
      expect(response.status).toBe(302);
      expect(response.headers.get("location")).toBe("tallylane://connector/callback?status=failed");
      expect(response.headers.get("cache-control")).toBe("no-store");
      const line = String(log.mock.calls[0]?.[0]);
      expect(JSON.parse(line)).toMatchObject({
        event: "api_error",
        status: 500,
        method: "GET",
        error: "Error",
      });
      expect(line).not.toMatch(/provider-code|token store write failed|aaaaaaaa/);
    } finally {
      complete.mockRestore();
      log.mockRestore();
    }
  });

  it("maps an unavailable database to a typed identity error", async () => {
    const response = await challenge('{"provider":"apple","intent":"register"}');
    expect(response.status).toBe(503);
    expect(apiErrorSchema.parse(await response.json()).code).toBe("UNAVAILABLE");
  });

  it("throttles repeated anonymous challenges and supplies Retry-After", async () => {
    let response: Response | undefined;
    for (let index = 0; index <= 30; index++) {
      response = await challenge("{}");
      if (response.status === 429) break;
      await response.body?.cancel();
    }
    expect(response?.status).toBe(429);
    expect(Number(response?.headers.get("retry-after"))).toBeGreaterThan(0);
    expect(apiErrorSchema.parse(await response?.json()).code).toBe("RATE_LIMITED");
  });

  const syntheticReference = "bf05aba4-fa90-4737-b904-6ff2c4d3d57f";
  it.each([
    ["POST", "/v1/me/support-requests"],
    ["GET", "/v1/me/support-requests/current"],
    ["GET", `/v1/me/support-requests/${syntheticReference}`],
    ["DELETE", `/v1/me/support-requests/${syntheticReference}`],
    ["POST", "/v1/admin/auth/challenges"],
    ["POST", "/v1/admin/auth/exchange"],
    ["POST", "/v1/admin/support-requests/lookup"],
    ["DELETE", "/v1/admin/sessions/current"],
  ])("enforces request limits on %s %s", async (method, path) => {
    if (method === "POST") {
      const oversized = await fetch(new URL(path, base), {
        method,
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ value: "x".repeat(16_384) }),
      });
      expect(oversized.status).toBe(413);
      const wrongType = await fetch(new URL(path, base), {
        method,
        headers: { "Content-Type": "text/plain" },
        body: "{}",
      });
      expect(wrongType.status).toBe(415);
    }
    let response: Response | undefined;
    for (let index = 0; index <= 30; index += 1) {
      response = await fetch(new URL(path, base), {
        method,
        ...(method === "POST" && { headers: { "Content-Type": "application/json" }, body: "{}" }),
      });
      if (response.status === 429) break;
      await response.body?.cancel();
    }
    expect(response?.status).toBe(429);
    expect(apiErrorSchema.parse(await response?.json()).code).toBe("RATE_LIMITED");
  });
});

it.each(["staging", "production"])("rejects synthetic credentials in %s", async (environment) => {
  await expect(
    createApi({
      API_ENV: environment,
      DATABASE_URL,
      SYNTHETIC_PROOF_SECRET: "synthetic-integration-secret-not-used-outside-tests",
    }),
  ).rejects.toThrow("Synthetic authentication requires a local environment");
  await expect(
    createApi({
      API_ENV: environment,
      DATABASE_URL,
      SYNTHETIC_STAFF_PROOF_SECRET: "synthetic-staff-proof-secret-only-for-tests",
    }),
  ).rejects.toThrow("Synthetic authentication requires a local environment");
});

it.each(["preview", "production"])("rejects synthetic auth on Vercel %s", async (environment) => {
  await expect(
    createApi({
      VERCEL_ENV: environment,
      DATABASE_URL,
      SYNTHETIC_PROOF_SECRET: "synthetic-local-secret-only-for-http-tests",
    }),
  ).rejects.toThrow("Synthetic authentication requires a local environment");
});

it("requires separate local proof secrets for staff and App accounts", async () => {
  const secret = "duplicate-synthetic-proof-secret-only-for-tests";
  await expect(
    createApi({
      API_ENV: "test",
      DATABASE_URL,
      SYNTHETIC_PROOF_SECRET: secret,
      SYNTHETIC_STAFF_PROOF_SECRET: secret,
    }),
  ).rejects.toThrow("Synthetic staff authentication requires a separate proof secret");
});

it.each([
  { vercelEnvironment: "production", apiEnvironment: "staging" },
  { vercelEnvironment: "preview", apiEnvironment: "development" },
])(
  "rejects an API environment override on Vercel $vercelEnvironment",
  ({ vercelEnvironment, apiEnvironment }) => {
    expect(() =>
      readConfiguration({
        API_ENV: apiEnvironment,
        VERCEL_ENV: vercelEnvironment,
        NODE_ENV: "production",
        DATABASE_URL,
        SWAGGER_ACCESS_SECRET: "swagger-fixture-only-for-environment-coverage",
      }),
    ).toThrow("API environment does not match the Vercel deployment target");
  },
);

it("rejects malformed database CA overrides and conflicting connection TLS arguments", async () => {
  await expect(
    createApi({ API_ENV: "staging", DATABASE_URL, DATABASE_CA_PEM: "invalid-certificate" }),
  ).rejects.toThrow("Invalid database CA certificate");
  await expect(
    createApi({
      API_ENV: "staging",
      DATABASE_URL: `${DATABASE_URL}?sslmode=disable`,
      DATABASE_CA_PEM: "configured-certificate",
    }),
  ).rejects.toThrow("Database CA configuration cannot be combined with URL TLS options");
});

it("validates API_PUBLIC_URL as an origin for webhook delivery", () => {
  expect(() =>
    readConfiguration({
      API_ENV: "test",
      DATABASE_URL,
      API_PUBLIC_URL: "http://127.0.0.1:3000",
    }),
  ).not.toThrow();
  expect(() =>
    readConfiguration({
      API_ENV: "test",
      DATABASE_URL,
      API_PUBLIC_URL: "https://api.tallylane.test",
    }),
  ).not.toThrow();
  expect(() =>
    readConfiguration({
      API_ENV: "test",
      DATABASE_URL,
      API_PUBLIC_URL: "https://web.tallylane.test/api",
    }),
  ).not.toThrow();
  for (const invalid of [
    "http://example.com",
    "https://user:pass@example.com",
    "https://example.com/path",
    "https://example.com/?query=1",
    "ftp://example.com",
  ]) {
    expect(() =>
      readConfiguration({ API_ENV: "test", DATABASE_URL, API_PUBLIC_URL: invalid }),
    ).toThrow("API_PUBLIC_URL must be an HTTPS origin, optionally under /api");
  }
});

// A production API also needs every Google sign-in setting.
const googleSignIn = {
  GOOGLE_CLIENT_ID: "app-audience.apps.googleusercontent.com",
  GOOGLE_IOS_CLIENT_ID: "ios-presenter.apps.googleusercontent.com",
};

it("requires API_PUBLIC_URL outside local environments", () => {
  for (const environment of ["staging", "production"] as const) {
    const deployed = { API_ENV: environment, DATABASE_URL, ...googleSignIn };
    expect(() => readConfiguration(deployed)).toThrow(
      "API_PUBLIC_URL is required outside local environments",
    );
    expect(() =>
      readConfiguration({ ...deployed, API_PUBLIC_URL: "https://api.tallylane.test" }),
    ).not.toThrow();
  }
});

it.each(Object.keys(googleSignIn))("does not start a production API without %s", (name) => {
  expect(() =>
    readConfiguration({
      API_ENV: "production",
      DATABASE_URL,
      API_PUBLIC_URL: "https://api.tallylane.test",
      ...googleSignIn,
      [name]: undefined,
    }),
  ).toThrow();
});

it("keeps the public address path prefix in a SePay webhook URL", () => {
  expect(sepayWebhookUrl("https://web.tallylane.test/api/", "token")).toBe(
    "https://web.tallylane.test/api/v1/webhooks/sepay/token",
  );
  expect(sepayWebhookUrl("http://127.0.0.1:3000", "token")).toBe(
    "http://127.0.0.1:3000/v1/webhooks/sepay/token",
  );
});

it("accepts only email addresses in ADMIN_EMAILS, and only with Google sign-in", () => {
  const local = { API_ENV: "test", DATABASE_URL, ...googleSignIn };
  expect(readConfiguration(local).ADMIN_EMAILS).toEqual([]);
  expect(readConfiguration({ ...local, ADMIN_EMAILS: "A@b.co, c@d.co," }).ADMIN_EMAILS).toEqual([
    "a@b.co",
    "c@d.co",
  ]);
  expect(() => readConfiguration({ ...local, ADMIN_EMAILS: "not-an-address" })).toThrow(
    "ADMIN_EMAILS",
  );
  expect(() =>
    readConfiguration({
      ...local,
      ADMIN_EMAILS: "a@b.co",
      SYNTHETIC_STAFF_PROOF_SECRET: "synthetic-staff-proof-secret-only-for-tests",
    }),
  ).toThrow("Admin and synthetic staff sign-in require separate environments");
  expect(() =>
    readConfiguration({ API_ENV: "test", DATABASE_URL, ADMIN_EMAILS: "a@b.co" }),
  ).toThrow("Admin sign-in requires the Google sign-in client");
});

it("protects Swagger UI, assets, and both raw document formats", async () => {
  const secret = "swagger-local-secret-for-the-http-contract-test-only";
  const app = await createApi({ API_ENV: "test", DATABASE_URL, SWAGGER_ACCESS_SECRET: secret });
  try {
    await app.listen(0, "127.0.0.1");
    const base = await app.getUrl();
    const authorization = "Basic " + Buffer.from("swagger:" + secret).toString("base64");
    const routes = [
      ["/docs", "text/html"],
      ["/docs/swagger-ui.css", "text/css"],
      ["/docs/swagger-ui-init.js", "javascript"],
      ["/docs/openapi.json", "application/json"],
      ["/docs/openapi.yaml", "yaml"],
    ] as const;
    for (const [path, mediaType] of routes) {
      const denied = await fetch(new URL(path, base));
      expect(denied.status, path).toBe(401);
      expect(denied.headers.get("www-authenticate")).toContain("Basic");
      const allowed = await fetch(new URL(path, base), { headers: { authorization } });
      expect(allowed.status, path).toBe(200);
      expect(allowed.headers.get("content-type")).toContain(mediaType);
      expect(allowed.headers.get("cache-control")).toBe("no-store");
      if (path === "/docs/openapi.json") {
        expect(await allowed.json()).toMatchObject({
          openapi: "3.1.0",
          paths: {
            "/v1/admin/support-requests/lookup": { post: { security: [{ staffSession: [] }] } },
          },
        });
      } else {
        await allowed.body?.cancel();
      }
    }
  } finally {
    await app.close();
  }
});
