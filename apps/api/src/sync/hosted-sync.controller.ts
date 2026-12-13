import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  HttpCode,
  Param,
  Post,
  Put,
  Query,
  Req,
  Res,
} from "@nestjs/common";
import type { NodeRequest, NodeResponse } from "@nestjs/platform-node";
import {
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiHeader,
  ApiQuery,
  ApiResponse,
  ApiTags,
} from "@nestjs/swagger";
import {
  API_ROUTES,
  syncChangeSchema,
  syncEnableSchema,
  syncFeedQuerySchema,
  syncFeedSchema,
  syncRecordRouteSchema,
  syncStatusSchema,
  syncUploadHeadersSchema,
  targetIdSchema,
  type SyncKind,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { maxCiphertext } from "./encrypted-object-store.js";
import { HostedSyncService } from "./hosted-sync.js";

@Controller()
@ApiTags("Hosted encrypted sync")
@ApiBearerAuth()
export class HostedSyncController {
  constructor(private readonly sync: HostedSyncService) {}

  @Get(API_ROUTES.syncStatus)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "Hosted sync state", syncStatusSchema, true)
  @ApiFailures(401, 429, 503)
  syncStatus(@CurrentSession() session: SessionPrincipal) {
    return this.sync.status(session);
  }

  @Post(API_ROUTES.syncStatus)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(syncEnableSchema)
  @ApiResult(200, "Explicit hosted sync opt-in", syncStatusSchema, true)
  @ApiFailures(400, 401, 429, 503)
  enableSync(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: syncEnableSchema }) approved: { approved: true },
  ) {
    void approved;
    return this.sync.enable(session);
  }

  @Get(API_ROUTES.syncFeed)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "after", schema: { type: "integer", minimum: 0 }, required: false })
  @ApiResult(200, "Up to 100 account-scoped changes", syncFeedSchema, true)
  @ApiFailures(400, 401, 404, 429, 503)
  syncFeed(
    @CurrentSession() session: SessionPrincipal,
    @Query({ schema: syncFeedQuerySchema }) query: { after?: number },
  ) {
    return this.sync.feed(session, query.after ?? 0);
  }

  @Put(API_ROUTES.syncRecord)
  @Header("Cache-Control", "no-store")
  @ApiConsumes("application/octet-stream")
  @ApiBody({ required: true, schema: { type: "string", format: "binary" } })
  @ApiHeader({ name: "Idempotency-Key", required: true })
  @ApiHeader({ name: "X-Base-Revision", required: true })
  @ApiHeader({
    name: "X-Resolve-Conflict",
    required: false,
    description: "Conflict version resolved by this confirmed ciphertext",
  })
  @ApiResult(
    200,
    "Immutable encrypted version stored, including conflicting edits",
    syncChangeSchema,
    true,
  )
  @ApiFailures(400, 401, 404, 409, 413, 415, 429, 503)
  async uploadVersion(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: syncRecordRouteSchema }) record: { kind: SyncKind; id: string },
    @Req() request: NodeRequest,
  ) {
    if (
      request.headers["content-type"] !== "application/octet-stream" ||
      request.headers["content-encoding"]
    ) {
      throw new ApiError("UNSUPPORTED_MEDIA_TYPE");
    }
    const checked = syncUploadHeadersSchema.safeParse(request.headers);
    if (!checked.success) throw new ApiError("INVALID_REQUEST");
    const length = request.headers["content-length"];
    if (!length || !/^\d+$/.test(length) || Number(length) < 1)
      throw new ApiError("INVALID_REQUEST");
    if (Number(length) > maxCiphertext) throw new ApiError("PAYLOAD_TOO_LARGE");
    const body = new Uint8Array(Number(length));
    let offset = 0;
    for await (const value of request) {
      const chunk = value as Buffer;
      if (offset + chunk.length > body.length) throw new ApiError("PAYLOAD_TOO_LARGE");
      body.set(chunk, offset);
      offset += chunk.length;
    }
    if (offset !== body.length) throw new ApiError("INVALID_REQUEST");
    return this.sync.store(
      session,
      record,
      checked.data["idempotency-key"],
      checked.data["x-base-revision"],
      body,
      checked.data["x-resolve-conflict"],
    );
  }

  @Delete(API_ROUTES.syncRecord)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiResult(
    204,
    "Tombstone written, including when the record is already deleted",
    undefined,
    true,
  )
  @ApiFailures(400, 401, 404, 429, 503)
  deleteRecord(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: syncRecordRouteSchema }) record: { kind: SyncKind; id: string },
  ) {
    return this.sync.tombstone(session, record);
  }

  @Get(API_ROUTES.syncVersion)
  @Header("Cache-Control", "no-store")
  @ApiResponse({
    status: 200,
    description: "Ciphertext for the selected version",
    content: { "application/octet-stream": { schema: { type: "string", format: "binary" } } },
  })
  @ApiFailures(400, 401, 404, 429, 503)
  async readVersion(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
    @Res() response: NodeResponse,
  ) {
    const data = await this.sync.read(session, target.id);
    response.setHeader("Content-Type", "application/octet-stream");
    response.end(data);
  }
}
