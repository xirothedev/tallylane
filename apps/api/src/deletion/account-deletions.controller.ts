import { Body, Controller, Get, Header, Headers, HttpCode, Param, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiParam, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  approvalSchema,
  deletionPreparationSchema,
  deletionStatusSchema,
  prepareDeletionSchema,
  targetIdSchema,
  type ApprovalRequest,
  type PrepareDeletionRequest,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { Anonymous, CurrentSession, bearerCredential } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { AccountDeletions } from "./account-deletions.js";

@Controller()
@ApiTags("App account deletion")
export class AccountDeletionsController {
  constructor(private readonly deletions: AccountDeletions) {}

  @Post(API_ROUTES.prepareDeletion)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiRequestBody(prepareDeletionSchema)
  @ApiResult(201, "Deletion prepared", deletionPreparationSchema, true)
  @ApiFailures(400, 401, 404, 409, 413, 415, 429, 500, 503)
  prepareDeletion(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: prepareDeletionSchema }) input: PrepareDeletionRequest,
  ) {
    return this.deletions.prepare(session, input);
  }

  @Post(API_ROUTES.confirmDeletion)
  @HttpCode(202)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(approvalSchema)
  @ApiResult(202, "Deletion confirmed", deletionStatusSchema, true)
  @ApiFailures(400, 401, 404, 413, 415, 429, 500, 503)
  confirmDeletion(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
    @Body({ schema: approvalSchema }) input: ApprovalRequest,
  ) {
    return this.deletions.confirm(session, target.id, input);
  }

  @Anonymous()
  @Get(API_ROUTES.deletionStatus)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("deletionReceipt")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Deletion status", deletionStatusSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  deletionStatus(
    @Headers("authorization") authorization: string | undefined,
    @Param({ schema: targetIdSchema }) target: { id: string },
  ) {
    return this.deletions.status(target.id, bearerCredential(authorization));
  }
}
