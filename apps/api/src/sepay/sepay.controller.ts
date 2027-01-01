import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  Headers,
  HttpCode,
  Param,
  Post,
  Put,
  Query,
  Req,
} from "@nestjs/common";
import { Throttle } from "@nestjs/throttler";
import { ApiBearerAuth, ApiHeader, ApiParam, ApiQuery, ApiTags } from "@nestjs/swagger";
import type { NodeRequest } from "@nestjs/platform-node";
import {
  API_ROUTES,
  sepayConnectionCreateSchema,
  sepayConnectionCredentialsSchema,
  sepayConnectionListSchema,
  sepayConnectionRotateSchema,
  sepayConnectionRouteSchema,
  sepayWebhookParamsSchema,
  sepayWebhookPayloadSchema,
  sepayWebhookResponseSchema,
  sepayWebhookTokenPattern,
  transactionsFeedQuerySchema,
  transactionsFeedSchema,
  transactionReviewRouteSchema,
  transactionReviewUpdateSchema,
  transactionSchema,
  type SepayWebhookPayload,
  type TransactionReviewUpdate,
  type TransactionsFeedQuery,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { isOriginUrl } from "../http/origin.js";
import { Anonymous, CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { SepayConnections } from "./sepay-connections.service.js";
import { SepayService } from "./sepay.service.js";

/** Clients page through the whole feed and save bulk decisions one row at a time. */
const OWNER_LIMIT = { default: { limit: 300, ttl: 60_000 } };

function requireWebhookApiKey(headers: Record<string, string | string[] | undefined>): string {
  const raw = headers.authorization;
  const value = Array.isArray(raw) ? raw[0] : raw;
  const secret = value?.match(/^Apikey\s+(\S+)$/i)?.[1];
  if (!secret) throw new ApiError("UNAUTHORIZED");
  return secret;
}

function requestOrigin(request: NodeRequest): string {
  const host = request.headers.host;
  if (!host) throw new ApiError("INVALID_REQUEST");
  const forwarded = request.headers["x-forwarded-proto"];
  const raw = Array.isArray(forwarded) ? forwarded[0] : forwarded?.split(",", 1)[0];
  const protocol = raw?.trim().toLowerCase() === "https" ? "https" : "http";
  try {
    const origin = new URL(`${protocol}://${host}`);
    if (!isOriginUrl(origin)) throw new Error("origin");
    return origin.origin;
  } catch {
    throw new ApiError("INVALID_REQUEST");
  }
}

@Controller()
@ApiTags("SePay")
export class SepayController {
  constructor(
    private readonly sepay: SepayService,
    private readonly connections: SepayConnections,
  ) {}

  @Anonymous()
  @Post(API_ROUTES.sepayWebhook)
  @Throttle({ default: { limit: 600, ttl: 60_000 } })
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiParam({
    name: "token",
    schema: { type: "string", pattern: sepayWebhookTokenPattern },
    required: true,
  })
  @ApiHeader({
    name: "Authorization",
    required: true,
    description: "SePay API key header: Apikey <connection secret>",
  })
  @ApiRequestBody(sepayWebhookPayloadSchema)
  @ApiResult(200, "Webhook accepted", sepayWebhookResponseSchema, true)
  @ApiFailures(400, 401, 413, 415, 429, 500, 503)
  async webhook(
    @Param({ schema: sepayWebhookParamsSchema }) { token }: { token: string },
    @Headers() headers: Record<string, string | string[] | undefined>,
    @Body({ schema: sepayWebhookPayloadSchema }) body: SepayWebhookPayload,
  ) {
    const connection = await this.connections.authenticateWebhook(
      token,
      requireWebhookApiKey(headers),
    );
    const result = await this.sepay.ingest(connection, body);
    return sepayWebhookResponseSchema.parse({
      success: true,
      duplicate: result.duplicate,
      possible: result.possible,
      ...(result.reason ? { reason: result.reason } : {}),
    });
  }

  @Get(API_ROUTES.sepayConnections)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(200, "Account-scoped SePay connections", sepayConnectionListSchema, true)
  @ApiFailures(401, 429, 500, 503)
  listConnections(@CurrentSession() session: SessionPrincipal) {
    return this.connections.list(session);
  }

  @Post(API_ROUTES.sepayConnections)
  @HttpCode(201)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiRequestBody(sepayConnectionCreateSchema)
  @ApiResult(
    201,
    "SePay connection created; webhook URL and API key shown once",
    sepayConnectionCredentialsSchema,
    true,
  )
  @ApiFailures(400, 401, 413, 415, 429, 500, 503)
  createConnection(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: sepayConnectionCreateSchema }) input: { label?: string },
    @Req() request: NodeRequest,
  ) {
    return this.connections.create(session, input, requestOrigin(request));
  }

  @Post(API_ROUTES.sepayConnectionRotate)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(sepayConnectionRotateSchema)
  @ApiResult(
    200,
    "SePay connection credentials rotated; new values shown once",
    sepayConnectionCredentialsSchema,
    true,
  )
  @ApiFailures(400, 401, 404, 409, 413, 415, 429, 500, 503)
  rotateConnection(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: sepayConnectionRouteSchema }) { id }: { id: string },
    @Req() request: NodeRequest,
  ) {
    return this.connections.rotate(session, id, requestOrigin(request));
  }

  @Delete(API_ROUTES.sepayConnection)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(204, "SePay connection revoked", undefined, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  revokeConnection(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: sepayConnectionRouteSchema }) { id }: { id: string },
  ) {
    return this.connections.revoke(session, id);
  }

  @Put(API_ROUTES.transactionReview)
  @Throttle(OWNER_LIMIT)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(transactionReviewUpdateSchema)
  @ApiResult(200, "Transaction with the recorded review", transactionSchema, true)
  @ApiFailures(400, 401, 404, 409, 413, 415, 429, 500, 503)
  review(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: transactionReviewRouteSchema }) { id }: { id: string },
    @Body({ schema: transactionReviewUpdateSchema }) input: TransactionReviewUpdate,
  ) {
    return this.sepay.review(session, id, input);
  }

  @Get(API_ROUTES.transactionsFeed)
  @Throttle(OWNER_LIMIT)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiQuery({
    name: "cursor",
    schema: { type: "string", pattern: "^(0|[1-9][0-9]{0,18})$" },
    required: false,
  })
  @ApiQuery({
    name: "limit",
    schema: { type: "integer", minimum: 1, maximum: 100 },
    required: false,
  })
  @ApiResult(200, "Up to 100 account-scoped transactions", transactionsFeedSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  feed(
    @CurrentSession() session: SessionPrincipal,
    @Query({ schema: transactionsFeedQuerySchema }) query: TransactionsFeedQuery,
  ) {
    return this.sepay.feed(session, query);
  }
}
