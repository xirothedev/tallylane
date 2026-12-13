import { Body, Controller, Delete, Get, Header, HttpCode, Param, Post, Res } from "@nestjs/common";
import type { NodeResponse } from "@nestjs/platform-node";
import { ApiBearerAuth, ApiParam, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  openSupportRequestSchema,
  supportReferenceSchema,
  supportRequestSchema,
  supportVerificationSchema,
  type OpenSupportRequest,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { DeletionSupportRequests } from "./deletion-support-requests.js";

@Controller()
@ApiTags("Deletion support")
@ApiBearerAuth()
export class DeletionSupportRequestsController {
  constructor(private readonly cases: DeletionSupportRequests) {}

  @Post(API_ROUTES.supportRequests)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(openSupportRequestSchema)
  @ApiResult(201, "Deletion support request opened", supportRequestSchema, true)
  @ApiResult(200, "Existing open deletion support request", supportRequestSchema, true)
  @ApiFailures(400, 401, 413, 415, 429, 500, 503)
  async openSupportRequest(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: openSupportRequestSchema }) input: OpenSupportRequest,
    @Res({ passthrough: true }) response: NodeResponse,
  ) {
    const result = await this.cases.open(session, input);
    response.statusCode = result.created ? 201 : 200;
    return result.request;
  }

  @Get(API_ROUTES.currentSupportRequest)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "Current deletion support request", supportRequestSchema, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  currentSupportRequest(@CurrentSession() session: SessionPrincipal) {
    return this.cases.status(session);
  }

  @Get(API_ROUTES.supportRequest)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "reference", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Deletion support request status", supportRequestSchema, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  supportRequestStatus(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: supportReferenceSchema }) { reference }: { reference: string },
  ) {
    return this.cases.status(session, reference);
  }

  @Get(API_ROUTES.supportVerification)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "reference", schema: { type: "string", format: "uuid" } })
  @ApiResult(
    200,
    "Verification state for the requesting App account",
    supportVerificationSchema,
    true,
  )
  @ApiFailures(400, 401, 404, 429, 500, 503)
  supportVerification(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: supportReferenceSchema }) input: { reference: string },
  ) {
    return this.cases.verification(session, input.reference);
  }

  @Delete(API_ROUTES.supportRequest)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "reference", schema: { type: "string", format: "uuid" } })
  @ApiResult(204, "Deletion support request closed", undefined, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  cancelSupportRequest(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: supportReferenceSchema }) { reference }: { reference: string },
  ) {
    return this.cases.cancel(session, reference);
  }
}
