import { Body, Controller, Delete, Get, Header, HttpCode, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  challengeRequestSchema,
  challengeResponseSchema,
  exchangeSchema,
  profileSchema,
  refreshSchema,
  sessionSchema,
  type ChallengeRequest,
  type ExchangeRequest,
  type RefreshRequest,
} from "@tallylane/contracts";
import { ApiFailures, ApiResult } from "../http/openapi-response.js";
import { Anonymous, CurrentSession } from "./access.guard.js";
import { IdentityService, type SessionPrincipal } from "./identity.service.js";

@Controller()
@ApiTags("App account")
export class IdentityController {
  constructor(private readonly identity: IdentityService) {}

  @Anonymous()
  @Post(API_ROUTES.challenge)
  @Header("Cache-Control", "no-store")
  @ApiResult(201, "Challenge issued", challengeResponseSchema, true)
  @ApiFailures(400, 413, 415, 429, 500, 503)
  challenge(@Body({ schema: challengeRequestSchema }) input: ChallengeRequest) {
    return this.identity.challenge(input);
  }

  @Anonymous()
  @Post(API_ROUTES.exchange)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "App session issued", sessionSchema, true)
  @ApiFailures(400, 401, 409, 413, 415, 429, 500, 503)
  exchange(@Body({ schema: exchangeSchema }) input: ExchangeRequest) {
    return this.identity.exchange(input);
  }

  @Anonymous()
  @Post(API_ROUTES.refresh)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "App session rotated", sessionSchema, true)
  @ApiFailures(400, 401, 413, 415, 429, 500, 503)
  refresh(@Body({ schema: refreshSchema }) input: RefreshRequest) {
    return this.identity.refresh(input.refreshToken);
  }

  @Delete(API_ROUTES.logout)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(204, "Current App session revoked", undefined, true)
  @ApiFailures(400, 401, 429, 500, 503)
  logout(@CurrentSession() session: SessionPrincipal) {
    return this.identity.logout(session);
  }

  @Get(API_ROUTES.profile)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(200, "Current App account profile", profileSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  profile(@CurrentSession() session: SessionPrincipal) {
    return this.identity.profile(session);
  }
}
