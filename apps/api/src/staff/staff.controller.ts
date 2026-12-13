import { Body, Controller, Delete, Header, HttpCode, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  challengeResponseSchema,
  exchangeSchema,
  staffChallengeRequestSchema,
  staffSessionSchema,
  staffSupportCaseSchema,
  staffSupportDecisionSchema,
  type StaffSupportDecision,
  staffSupportLookupSchema,
  type ExchangeRequest,
  type StaffSupportLookup,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { Anonymous, CurrentStaff, StaffOnly } from "../identity/access.guard.js";
import { StaffSessions, type StaffPrincipal } from "./staff-sessions.js";
import { StaffSupport } from "./staff-support.js";

@Controller()
@ApiTags("Staff")
export class StaffController {
  constructor(
    private readonly sessions: StaffSessions,
    private readonly support: StaffSupport,
  ) {}

  @Anonymous()
  @Post(API_ROUTES.staffChallenge)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(staffChallengeRequestSchema)
  @ApiResult(201, "Local synthetic staff challenge issued", challengeResponseSchema, true)
  @ApiFailures(400, 413, 415, 429, 500, 503)
  staffChallenge(@Body({ schema: staffChallengeRequestSchema }) input: object) {
    void input;
    return this.sessions.challenge();
  }

  @Anonymous()
  @Post(API_ROUTES.staffExchange)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(exchangeSchema)
  @ApiResult(200, "Local synthetic staff session issued", staffSessionSchema, true)
  @ApiFailures(400, 401, 413, 415, 429, 500, 503)
  staffExchange(@Body({ schema: exchangeSchema }) input: ExchangeRequest) {
    return this.sessions.exchange(input);
  }

  @StaffOnly()
  @Delete(API_ROUTES.staffLogout)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiResult(204, "Staff session revoked", undefined, true)
  @ApiFailures(400, 401, 429, 500, 503)
  staffLogout(@CurrentStaff() staff: StaffPrincipal) {
    return this.sessions.logout(staff);
  }

  @StaffOnly("read_support_case")
  @Post(API_ROUTES.staffSupportLookup)
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiRequestBody(staffSupportLookupSchema)
  @ApiResult(200, "Audited support case details", staffSupportCaseSchema, true)
  @ApiFailures(400, 401, 403, 404, 413, 415, 429, 500, 503)
  staffSupportLookup(
    @CurrentStaff() staff: StaffPrincipal,
    @Body({ schema: staffSupportLookupSchema }) input: StaffSupportLookup,
  ) {
    return this.support.lookup(staff, input);
  }
  @StaffOnly("verify_support_case")
  @Post(API_ROUTES.staffSupportDecision)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiRequestBody(staffSupportDecisionSchema)
  @ApiResult(204, "Audited support decision recorded", undefined, true)
  @ApiFailures(400, 401, 403, 404, 409, 413, 415, 429, 500, 503)
  staffSupportDecision(
    @CurrentStaff() staff: StaffPrincipal,
    @Body({ schema: staffSupportDecisionSchema }) input: StaffSupportDecision,
  ) {
    return this.support.decide(staff, input);
  }
}
