import { Catch, HttpException, type ArgumentsHost, type ExceptionFilter } from "@nestjs/common";
import type { NodeRequest, NodeResponse } from "@nestjs/platform-node";
import { API_ROUTES, type ApiErrorCode } from "@tallylane/contracts";
import { randomUUID } from "node:crypto";
import { sqlState } from "../database-errors.js";

const safeErrors = {
  INVALID_REQUEST: [400, "The request is invalid."],
  UNAUTHORIZED: [401, "Valid credentials are required."],
  FORBIDDEN: [403, "Permission is required for this operation."],
  NOT_FOUND: [404, "The endpoint was not found."],
  CONFLICT: [409, "The operation conflicts with the current account state."],
  REGISTRATION_REQUIRED: [409, "Registration is required."],
  PAYLOAD_TOO_LARGE: [413, "The request is too large."],
  UNSUPPORTED_MEDIA_TYPE: [415, "Send the request as JSON."],
  RATE_LIMITED: [429, "Too many requests."],
  UNAVAILABLE: [503, "The service is unavailable."],
  INTERNAL_ERROR: [500, "The service could not complete the request."],
  // Last, so a plain 403 still reads as FORBIDDEN.
  QUOTA_EXCEEDED: [403, "The account storage limit has been reached."],
} as const satisfies Record<ApiErrorCode, readonly [number, string]>;

export function safeErrorCode(status: number) {
  return (Object.keys(safeErrors) as ApiErrorCode[]).find((code) => safeErrors[code][0] === status);
}

function databaseIsUnavailable(error: unknown) {
  return (
    (typeof error === "object" &&
      error !== null &&
      "kind" in error &&
      (error as { kind?: unknown }).kind === "sql_connection") ||
    [
      "08000",
      "08003",
      "08006",
      "08001",
      "08004",
      "08007",
      "08P01",
      "53300",
      "57P01",
      "57P02",
      "57P03",
    ].includes(sqlState(error) ?? "") ||
    (error instanceof Error &&
      ["DRIVER.CONNECTION_FAILED", "DRIVER.CLOSED", "RUNTIME.ABORTED"].some((code) =>
        error.message.includes(code),
      ))
  );
}

export class ApiError extends HttpException {
  constructor(readonly code: keyof typeof safeErrors) {
    const [status, message] = safeErrors[code];
    super(message, status);
  }
}

@Catch()
export class ApiErrorFilter implements ExceptionFilter {
  catch(error: unknown, host: ArgumentsHost) {
    const context = host.switchToHttp();
    const req = context.getRequest<NodeRequest>();
    const res = context.getResponse<NodeResponse>();
    const status =
      error instanceof HttpException ? error.getStatus() : databaseIsUnavailable(error) ? 503 : 500;
    const code =
      error instanceof ApiError ? error.code : (safeErrorCode(status) ?? "INTERNAL_ERROR");
    const [responseStatus, message] = safeErrors[code];
    const requestId = randomUUID();
    if (responseStatus >= 500) {
      // Never log the URL, message or details: they can hold a webhook token or personal data.
      const { route } = req as { route?: { path?: unknown } };
      console.error(
        JSON.stringify({
          event: "api_error",
          requestId,
          status: responseStatus,
          method: req.method,
          route: typeof route?.path === "string" ? route.path : null,
          error: error instanceof Error ? error.constructor.name : typeof error,
          sqlState: sqlState(error) ?? null,
        }),
      );
    }
    res.setHeader("Cache-Control", "no-store");
    const path = req.url?.split("?", 1)[0];
    if (path === API_ROUTES.connectorGoogleCallback) {
      const redirect = new URL("tallylane://connector/callback");
      redirect.searchParams.set("status", "failed");
      res.setHeader("Referrer-Policy", "no-referrer");
      res.redirect(302, redirect.href);
      return;
    }
    if (
      responseStatus === 401 &&
      (req.method === "GET" || req.method === "DELETE" || req.headers.authorization)
    ) {
      res.setHeader("WWW-Authenticate", "Bearer");
    }
    res.status(responseStatus).json({ code, message, requestId });
  }
}
