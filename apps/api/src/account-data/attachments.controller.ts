import { Body, Controller, Delete, Get, Header, HttpCode, Param, Put } from "@nestjs/common";
import { ApiBearerAuth, ApiParam, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  attachmentRouteSchema,
  attachmentSchema,
  attachmentUploadSchema,
  type AttachmentRoute,
  type AttachmentUpload,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { AttachmentsService } from "./attachments.service.js";

@Controller()
@ApiTags("Account data")
@ApiBearerAuth()
export class AttachmentsController {
  constructor(private readonly attachments: AttachmentsService) {}

  @Put(API_ROUTES.attachment)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(attachmentUploadSchema)
  @ApiResult(204, "Attachment stored", undefined, true)
  @ApiFailures(400, 401, 403, 409, 413, 415, 429, 500, 503)
  async put(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: attachmentRouteSchema }) route: AttachmentRoute,
    @Body({ schema: attachmentUploadSchema }) input: AttachmentUpload,
  ) {
    await this.attachments.put(session, route.id, input);
  }

  @Get(API_ROUTES.attachment)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Attachment contents", attachmentSchema, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  get(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: attachmentRouteSchema }) route: AttachmentRoute,
  ) {
    return this.attachments.get(session, route.id);
  }

  @Delete(API_ROUTES.attachment)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(204, "Attachment removed", undefined, true)
  @ApiFailures(400, 401, 429, 500, 503)
  async remove(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: attachmentRouteSchema }) route: AttachmentRoute,
  ) {
    await this.attachments.remove(session, route.id);
  }
}
