import { applyDecorators } from "@nestjs/common";
import { ApiResponse } from "@nestjs/swagger";
import { z } from "zod";

export function openApiSchema(schema: z.ZodType) {
  const specification = z.toJSONSchema(schema);
  delete specification.$schema;
  return specification;
}

export function ApiResult(status: number, description: string, schema?: z.ZodType) {
  return ApiResponse({ status, description, ...(schema && { schema: openApiSchema(schema) }) });
}

const errorDescriptions = {
  400: "Invalid request",
  401: "Invalid credentials",
  409: "Explicit registration required after verification",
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
        schema: { $ref: "#/components/schemas/ApiError" },
      }),
    ),
  );
}
