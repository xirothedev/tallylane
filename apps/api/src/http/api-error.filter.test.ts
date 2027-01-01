import { afterEach, describe, expect, it, vi } from "vitest";
import type { ArgumentsHost } from "@nestjs/common";
import { ApiErrorFilter } from "./api-error.filter.js";

function responseRecorder() {
  const response = {
    headers: new Map<string, string>(),
    statusCode: 0,
    body: undefined as unknown,
    setHeader(name: string, value: string) {
      this.headers.set(name, value);
    },
    status(code: number) {
      this.statusCode = code;
      return this;
    },
    json(body: unknown) {
      this.body = body;
      return this;
    },
    redirect(status: number, url: string) {
      this.statusCode = status;
      this.body = url;
      return this;
    },
  };
  const host = {
    switchToHttp: () => ({
      getRequest: () => ({
        method: "GET",
        headers: {},
        url: "/v1/webhooks/sepay/secret-token",
        route: { path: "/v1/webhooks/sepay/:token" },
      }),
      getResponse: () => response,
    }),
  } as unknown as ArgumentsHost;
  return { host, response };
}

describe("ApiErrorFilter", () => {
  afterEach(() => vi.restoreAllMocks());

  it("logs the route template, error class and SQLSTATE without request details", () => {
    const log = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const error = Object.assign(new TypeError("private detail"), { sqlState: "22P05" });

    new ApiErrorFilter().catch(error, responseRecorder().host);

    const line = String(log.mock.calls[0]?.[0]);
    expect(JSON.parse(line)).toEqual({
      event: "api_error",
      requestId: expect.any(String),
      status: 500,
      method: "GET",
      route: "/v1/webhooks/sepay/:token",
      error: "TypeError",
      sqlState: "22P05",
    });
    expect(line).not.toMatch(/private detail|secret-token/);
  });

  it("logs an unexpected Google callback failure and still returns to the app", () => {
    const log = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const response = {
      headers: new Map<string, string>(),
      statusCode: 0,
      body: undefined as unknown,
      setHeader(name: string, value: string) {
        this.headers.set(name, value);
      },
      status(code: number) {
        this.statusCode = code;
        return this;
      },
      json(body: unknown) {
        this.body = body;
        return this;
      },
      redirect(status: number, url: string) {
        this.statusCode = status;
        this.body = url;
        return this;
      },
    };
    const host = {
      switchToHttp: () => ({
        getRequest: () => ({
          method: "GET",
          headers: {},
          url: "/v1/me/connectors/google/callback?state=secret-state&code=secret-code",
          route: { path: "/v1/me/connectors/google/callback" },
        }),
        getResponse: () => response,
      }),
    } as unknown as ArgumentsHost;

    new ApiErrorFilter().catch(new TypeError("token store write failed"), host);

    expect(response.statusCode).toBe(302);
    expect(response.body).toBe("tallylane://connector/callback?status=failed");
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    const line = String(log.mock.calls[0]?.[0]);
    expect(JSON.parse(line)).toMatchObject({
      event: "api_error",
      status: 500,
      method: "GET",
      route: "/v1/me/connectors/google/callback",
      error: "TypeError",
    });
    expect(line).not.toMatch(/secret-state|secret-code|token store write failed/);
  });

  it("maps a nested driver SQLSTATE to unavailable", () => {
    const { host, response } = responseRecorder();
    const error = Object.assign(new Error("Transaction commit failed"), {
      code: "RUNTIME.TRANSACTION_COMMIT_FAILED",
      details: {
        commitError: Object.assign(new Error("connection failed"), {
          code: "DRIVER.CONNECTION_FAILED",
          meta: { sqlState: "08006" },
        }),
      },
    });

    new ApiErrorFilter().catch(error, host);

    expect(response.statusCode).toBe(503);
    expect(response.body).toMatchObject({ code: "UNAVAILABLE" });
  });
});
