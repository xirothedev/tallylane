import { Body, Controller, Delete, Get, Header, HttpCode, Param, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiParam, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  approvalSchema,
  challengeResponseSchema,
  exchangeSchema,
  linkSchema,
  protectedChallengeSchema,
  targetIdSchema,
  type ApprovalRequest,
  type ExchangeRequest,
  type ProtectedChallengeRequest,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "./access.guard.js";
import type { SessionPrincipal } from "./identity.service.js";
import { ProtectedProofs } from "./protected-proofs.js";
import { SignInLinks } from "./sign-in-links.js";

@Controller()
@ApiTags("App account")
@ApiBearerAuth()
export class SignInLinksController {
  constructor(
    private readonly proofs: ProtectedProofs,
    private readonly links: SignInLinks,
  ) {}

  @Post(API_ROUTES.protectedChallenge)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(protectedChallengeSchema)
  @ApiResult(201, "Protected challenge issued", challengeResponseSchema, true)
  @ApiFailures(400, 401, 404, 413, 415, 429, 500, 503)
  protectedChallenge(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: protectedChallengeSchema }) input: ProtectedChallengeRequest,
  ) {
    return this.proofs.challenge(session, input);
  }

  @Post(API_ROUTES.signInLinks)
  @Header("Cache-Control", "no-store")
  @ApiResult(201, "Pending sign-in link created", linkSchema, true)
  @ApiFailures(400, 401, 409, 413, 415, 429, 500, 503)
  proposeLink(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: exchangeSchema }) input: ExchangeRequest,
  ) {
    return this.links.propose(session, input);
  }

  @Get(API_ROUTES.signInLink)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Sign-in link status", linkSchema, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  linkStatus(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
  ) {
    return this.links.status(session, target.id);
  }

  @Post(API_ROUTES.confirmLink)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Sign-in link confirmed", linkSchema, true)
  @ApiFailures(400, 401, 404, 409, 413, 415, 429, 500, 503)
  confirmLink(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
    @Body({ schema: approvalSchema }) input: ApprovalRequest,
  ) {
    return this.links.confirm(session, target.id, input);
  }

  @Delete(API_ROUTES.signInLink)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(204, "Pending sign-in link canceled", undefined, true)
  @ApiFailures(400, 401, 404, 409, 429, 500, 503)
  cancelLink(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
  ) {
    return this.links.cancel(session, target.id);
  }

  @Post(API_ROUTES.unlink)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(204, "Secondary sign-in method unlinked", undefined, true)
  @ApiFailures(400, 401, 404, 413, 415, 429, 500, 503)
  unlink(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: targetIdSchema }) target: { id: string },
    @Body({ schema: approvalSchema }) input: ApprovalRequest,
  ) {
    return this.links.unlink(session, target.id, input);
  }
}
