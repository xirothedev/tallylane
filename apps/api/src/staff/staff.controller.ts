import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  HttpCode,
  Param,
  Post,
  Query,
} from "@nestjs/common";
import { ApiBearerAuth, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  challengeResponseSchema,
  exchangeSchema,
  staffChallengeRequestSchema,
  staffSessionSchema,
  staffSupportCaseSchema,
  staffSupportAccountSchema,
  staffSupportDecisionSchema,
  staffSupportQueueQuerySchema,
  staffSupportQueueSchema,
  supportReferenceSchema,
  type StaffSupportQueueQuery,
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
  @ApiResult(201, "Staff sign-in challenge issued", challengeResponseSchema, true)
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
  @ApiResult(
    200,
    "Staff session issued to an ADMIN_EMAILS account or a local synthetic identity",
    staffSessionSchema,
    true,
  )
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
  @StaffOnly("read_support_queue")
  @Get(API_ROUTES.staffSupportQueue)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiQuery({ name: "cursor", schema: { type: "string", format: "uuid" }, required: false })
  @ApiQuery({ name: "status", enum: ["open", "closed"], required: false })
  @ApiResult(
    200,
    "Audited assigned queue, up to 25 support requests",
    staffSupportQueueSchema,
    true,
  )
  @ApiFailures(400, 401, 403, 429, 500, 503)
  staffSupportQueue(
    @CurrentStaff() staff: StaffPrincipal,
    @Query({ schema: staffSupportQueueQuerySchema }) query: StaffSupportQueueQuery,
  ) {
    return this.support.queue(staff, query);
  }

  @StaffOnly("read_support_queue")
  @Get(API_ROUTES.staffSupportAccount)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiResult(
    200,
    "Minimal account summary for an assigned support case",
    staffSupportAccountSchema,
    true,
  )
  @ApiFailures(400, 401, 403, 404, 429, 503)
  staffSupportAccount(
    @CurrentStaff() staff: StaffPrincipal,
    @Param({ schema: supportReferenceSchema }) input: { reference: string },
  ) {
    return this.support.accountSummary(staff, input.reference);
  }

  @StaffOnly("assign_support_case")
  @Post(API_ROUTES.staffSupportAssignment)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiRequestBody(supportReferenceSchema)
  @ApiResult(
    204,
    "Audited assignment of an available case to the signed-in staff member",
    undefined,
    true,
  )
  @ApiFailures(400, 401, 403, 404, 409, 413, 415, 429, 500, 503)
  staffSupportAssignment(
    @CurrentStaff() staff: StaffPrincipal,
    @Body({ schema: supportReferenceSchema }) input: { reference: string },
  ) {
    return this.support.assign(staff, input.reference);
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
