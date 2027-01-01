import { Body, Controller, Get, Header, HttpCode, Param, Post, Req, Res } from "@nestjs/common";
import type { NodeRequest, NodeResponse } from "@nestjs/platform-node";
import { ApiBearerAuth, ApiParam, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  connectorAuthorizationSchema,
  connectorConsentSchema,
  connectorGoogleCallbackQuerySchema,
  connectorLinkSchema,
  connectorListSchema,
  connectorTargetSchema,
  skillListSchema,
  type ConnectorConsent,
  type ConnectorId,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { Anonymous, CurrentSession } from "../identity/access.guard.js";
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

  @Post(API_ROUTES.connectorAuthorization)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiParam({
    name: "id",
    schema: { type: "string", enum: ["google-drive", "google-calendar", "context7"] },
  })
  @ApiRequestBody(connectorConsentSchema)
  @ApiResult(200, "Browser authorization URL for a connector", connectorAuthorizationSchema, true)
  @ApiFailures(400, 401, 403, 404, 413, 415, 429, 503)
  authorization(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: connectorTargetSchema }) target: { id: ConnectorId },
    @Body({ schema: connectorConsentSchema }) consent: ConnectorConsent,
  ) {
    return this.links.beginAuthorization(session.accountId, target.id, consent);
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

  @Anonymous()
  @Get(API_ROUTES.connectorGoogleCallback)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "state", required: true, description: "One-use OAuth browser state" })
  @ApiQuery({ name: "code", required: true, description: "Authorization code supplied by Google" })
  @ApiResult(
    302,
    "Redirect back to the app after Google connector authorization, including a failed status when the browser round-trip cannot finish or the API cannot serve the callback",
    undefined,
    true,
  )
  async googleCallback(@Req() request: NodeRequest, @Res() response: NodeResponse) {
    const redirect = new URL("tallylane://connector/callback");
    const query = connectorGoogleCallbackQuerySchema.safeParse(request.query);
    if (!query.success || "error" in query.data) {
      redirect.searchParams.set("status", "failed");
    } else {
      try {
        const linked = await this.links.completeAuthorization(
          query.data.state,
          query.data.code,
          query.data.scope,
        );
        redirect.searchParams.set("connector", linked.id);
        redirect.searchParams.set("status", "linked");
      } catch (error) {
        if (!(error instanceof ApiError)) throw error;
        redirect.searchParams.set("status", "failed");
      }
    }
    response.setHeader("Cache-Control", "no-store");
    response.setHeader("Referrer-Policy", "no-referrer");
    response.redirect(302, redirect.href);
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
