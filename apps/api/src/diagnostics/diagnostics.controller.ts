import {
  Body,
  Controller,
  Get,
  Header,
  Headers,
  HttpCode,
  Inject,
  Post,
  Query,
} from "@nestjs/common";
import { ApiBearerAuth, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  diagnosticsAcceptedSchema,
  diagnosticsBatchSchema,
  diagnosticsQuerySchema,
  diagnosticsReportSchema,
  type DiagnosticsBatch,
  type DiagnosticsQuery,
} from "@tallylane/contracts";
import type { z } from "zod";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { Operations } from "../operations/operations.js";
import { Anonymous, StaffOnly } from "../identity/access.guard.js";

@Controller()
@ApiTags("Aggregate diagnostics")
export class DiagnosticsController {
  constructor(
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    private readonly operations: Operations,
  ) {}

  @Anonymous()
  @Post(API_ROUTES.diagnosticsBatch)
  @HttpCode(202)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(diagnosticsBatchSchema)
  @ApiResult(202, "Anonymous diagnostic batch durably recorded", diagnosticsAcceptedSchema, true)
  @ApiFailures(400, 409, 413, 415, 429, 503)
  async diagnosticsBatch(
    @Headers("content-length") length: string | undefined,
    @Body({ schema: diagnosticsBatchSchema }) body: DiagnosticsBatch,
  ) {
    if (!length || !/^\d+$/.test(length)) throw new ApiError("INVALID_REQUEST");
    if (Number(length) > 8_192) throw new ApiError("PAYLOAD_TOO_LARGE");
    await this.operations.requireEnabled("remote_diagnostics");
    return this.requestWorker("/batches", body, diagnosticsAcceptedSchema);
  }

  @StaffOnly("read_diagnostics")
  @Get(API_ROUTES.diagnosticsAggregates)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiQuery({ name: "day", schema: { type: "string", format: "date" }, required: true })
  @ApiResult(
    200,
    "Closed UTC-day aggregate cells for staff with read_diagnostics",
    diagnosticsReportSchema,
    true,
  )
  @ApiFailures(400, 401, 403, 429, 503)
  async diagnosticsAggregates(@Query({ schema: diagnosticsQuerySchema }) input: DiagnosticsQuery) {
    return this.requestWorker("/aggregates", input, diagnosticsReportSchema);
  }

  private async requestWorker<T>(pathname: string, body: object, schema: z.ZodType<T>) {
    const { DIAGNOSTICS_WORKER_URL: origin, DIAGNOSTICS_SERVICE_SECRET: secret } = this.config;
    if (!origin || !secret) throw new ApiError("UNAVAILABLE");
    try {
      const response = await fetch(new URL(pathname, origin), {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${secret}` },
        body: JSON.stringify(body),
        redirect: "error",
        signal: AbortSignal.timeout(2_000),
      });
      switch (response.status) {
        case 400:
          throw new ApiError("INVALID_REQUEST");
        case 409:
          throw new ApiError("CONFLICT");
        case 413:
          throw new ApiError("PAYLOAD_TOO_LARGE");
        case 429:
          throw new ApiError("RATE_LIMITED");
      }
      if (!response.ok) throw new ApiError("UNAVAILABLE");
      return schema.parse(await response.json());
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError("UNAVAILABLE");
    }
  }
}
