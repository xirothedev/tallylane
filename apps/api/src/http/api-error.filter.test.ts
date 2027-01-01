import { describe, expect, it } from "vitest";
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
  };
  const host = {
    switchToHttp: () => ({
      getRequest: () => ({ method: "GET", headers: {} }),
      getResponse: () => response,
    }),
  } as unknown as ArgumentsHost;
  return { host, response };
}

describe("ApiErrorFilter", () => {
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
