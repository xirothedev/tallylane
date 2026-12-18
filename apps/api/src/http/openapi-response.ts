import type { ApiErrorCode } from "@tallylane/contracts";
import { applyDecorators } from "@nestjs/common";
import {
  ApiBody,
  ApiResponse,
  type ApiBodyOptions,
  type ApiResponseOptions,
} from "@nestjs/swagger";
import { z } from "zod";
import { safeErrorCode } from "./api-error.filter.js";

export function openApiSchema(schema: z.ZodType) {
  const specification = z.toJSONSchema(schema);
  delete specification.$schema;
  return specification;
}

const noStore = { schema: { type: "string", enum: ["no-store"] } };

export function ApiRequestBody(schema: z.ZodType) {
  type BodySchema = Extract<ApiBodyOptions, { schema: unknown }>["schema"];
  return ApiBody({ schema: openApiSchema(schema) as BodySchema });
}

type ResponseContent = NonNullable<ApiResponseOptions["content"]>;
type ResponseSchema = ResponseContent[keyof ResponseContent]["schema"];

/** Documents a server-sent events response with the schema of its event payloads. */
export function ApiStreamResult(description: string, schema: z.ZodType) {
  return ApiResponse({
    status: 200,
    description,
    content: {
      "text/event-stream": { schema: openApiSchema(schema) as ResponseSchema },
    },
  });
}

export function ApiResult(
  status: number,
  description: string,
  schema?: z.ZodType,
  preventCaching = false,
) {
  return ApiResponse({
    status,
    description,
    ...(schema && { schema: openApiSchema(schema) }),
    ...(preventCaching && { headers: { "Cache-Control": noStore } }),
  });
}

const errorDescriptions = {
  400: "Invalid request",
  401: "Invalid credentials",
  403: "Insufficient permission",
  404: "Target not found",
  409: "Conflict with current account state",
  413: "Request too large",
  415: "Expected JSON",
  429: "Rate limit reached",
  500: "Internal error",
  503: "Service unavailable",
} as const;

export function ApiFailures(...statuses: (keyof typeof errorDescriptions)[]) {
  return applyDecorators(
    ...statuses.map((status) =>
      ApiResponse({
        status,
        description: errorDescriptions[status],
        schema: {
          allOf: [
            { $ref: "#/components/schemas/ApiError" },
            {
              type: "object",
              properties: {
                code: {
                  ...(status === 409
                    ? { enum: ["CONFLICT", "REGISTRATION_REQUIRED"] satisfies ApiErrorCode[] }
                    : { const: safeErrorCode(status) }),
                },
              },
            },
          ],
        },
        headers: {
          "Cache-Control": noStore,
          ...(status === 429 && {
            "Retry-After": { schema: { type: "integer", minimum: 1 } },
          }),
        },
      }),
    ),
  );
}
