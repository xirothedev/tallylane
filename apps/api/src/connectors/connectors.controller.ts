import { Body, Controller, Get, Header, HttpCode, Param, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiParam, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  connectorConsentSchema,
  connectorLinkSchema,
  connectorListSchema,
  connectorTargetSchema,
  skillListSchema,
  type ConnectorConsent,
  type ConnectorId,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { ConnectorLinks } from "./connector-links.js";

@Controller()
@ApiTags("Connectors")
export class ConnectorsController {
  constructor(private readonly links: ConnectorLinks) {}

  @Get(API_ROUTES.connectors)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(200, "Connector link status for the signed-in account", connectorListSchema, true)
  @ApiFailures(401, 429, 503)
  list(@CurrentSession() session: SessionPrincipal) {
    return this.links.list(session.accountId);
  }

  @Post(API_ROUTES.connectorLink)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({
    name: "id",
    schema: { type: "string", enum: ["google-drive", "google-calendar", "context7"] },
  })
  @ApiRequestBody(connectorConsentSchema)
  @ApiResult(200, "Connector link result", connectorLinkSchema, true)
  @ApiFailures(400, 401, 403, 404, 413, 415, 429, 503)
  link(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: connectorTargetSchema }) target: { id: ConnectorId },
    @Body({ schema: connectorConsentSchema }) consent: ConnectorConsent,
  ) {
    return this.links.link(session.accountId, target.id, consent);
  }

  @Post(API_ROUTES.connectorRevoke)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({
    name: "id",
    schema: { type: "string", enum: ["google-drive", "google-calendar", "context7"] },
  })
  @ApiResult(200, "Connector revoked", connectorLinkSchema, true)
  @ApiFailures(400, 401, 404, 429, 503)
  revoke(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: connectorTargetSchema }) target: { id: ConnectorId },
  ) {
    return this.links.revoke(session.accountId, target.id);
  }

  @Get(API_ROUTES.skills)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(200, "Skills from linked MCP connectors", skillListSchema, true)
  @ApiFailures(401, 429, 503)
  skills(@CurrentSession() session: SessionPrincipal) {
    return this.links.skills(session.accountId);
  }
}
