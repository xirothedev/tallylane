import { Body, Controller, Get, Header, HttpCode, Param, Post, Query } from "@nestjs/common";
import { ApiBearerAuth, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  auditEventsSchema,
  auditQuerySchema,
  type AuditQuery,
  incidentQuerySchema,
  incidentSchema,
  incidentsSchema,
  rolloutChangeSchema,
  rolloutStateSchema,
  clientCapabilitiesSchema,
  rolloutStatesSchema,
  serviceStatusSchema,
  targetIdSchema,
  type IncidentQuery,
  type RolloutChange,
} from "@tallylane/contracts";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { Anonymous, CurrentStaff, StaffOnly } from "../identity/access.guard.js";
import type { StaffPrincipal } from "../staff/staff-sessions.js";
import { Operations } from "./operations.js";

@Controller()
@ApiTags("Operations")
export class OperationsController {
  constructor(private readonly operations: Operations) {}

  @StaffOnly()
  @Get(API_ROUTES.adminAuditEvents)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiQuery({ name: "domain", enum: ["support", "operations"], required: true })
  @ApiQuery({ name: "cursor", schema: { type: "string", format: "uuid" }, required: false })
  @ApiResult(
    200,
    "Audit events for staff with the matching domain permission",
    auditEventsSchema,
    true,
  )
  @ApiFailures(400, 401, 403, 429, 503)
  audit(
    @CurrentStaff() staff: StaffPrincipal,
    @Query({ schema: auditQuerySchema }) query: AuditQuery,
  ) {
    return this.operations.audit(staff, query);
  }

  @StaffOnly("read_operations")
  @Get(API_ROUTES.adminServiceStatus)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiResult(200, "Current deployed API and database status", serviceStatusSchema, true)
  @ApiFailures(401, 403, 429, 503)
  serviceStatus() {
    return this.operations.serviceStatus();
  }

  @StaffOnly("read_operations")
  @Get(API_ROUTES.adminIncidents)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiQuery({ name: "cursor", schema: { type: "string", format: "uuid" }, required: false })
  @ApiQuery({ name: "status", enum: ["investigating", "monitoring", "resolved"], required: false })
  @ApiResult(200, "Bounded incident page", incidentsSchema, true)
  @ApiFailures(400, 401, 403, 429, 503)
  incidents(@Query({ schema: incidentQuerySchema }) query: IncidentQuery) {
    return this.operations.incidents(query);
  }

  @StaffOnly("read_operations")
  @Get(API_ROUTES.adminIncident)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiResult(200, "Incident status and affected dependency", incidentSchema, true)
  @ApiFailures(400, 401, 403, 404, 429, 503)
  incident(@Param({ schema: targetIdSchema }) input: { id: string }) {
    return this.operations.incident(input.id);
  }

  @StaffOnly("read_rollout")
  @Get(API_ROUTES.adminRollout)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth("staffSession")
  @ApiResult(200, "Current rollout revisions", rolloutStatesSchema, true)
  @ApiFailures(401, 403, 429, 503)
  adminRollout() {
    return this.operations.rollout();
  }

  @StaffOnly("change_rollout")
  @Post(API_ROUTES.adminRollout)
  @Header("Cache-Control", "no-store")
  @HttpCode(200)
  @ApiBearerAuth("staffSession")
  @ApiRequestBody(rolloutChangeSchema)
  @ApiResult(200, "Audited rollout revision", rolloutStateSchema, true)
  @ApiFailures(400, 401, 403, 404, 409, 413, 415, 429, 503)
  changeRollout(
    @CurrentStaff() staff: StaffPrincipal,
    @Body({ schema: rolloutChangeSchema }) input: RolloutChange,
  ) {
    return this.operations.change(staff, input);
  }

  @Anonymous()
  @Get(API_ROUTES.clientCapabilities)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "Available connected capabilities and expiration", clientCapabilitiesSchema, true)
  @ApiFailures(429, 503)
  clientCapabilities() {
    return this.operations.clientCapabilities();
  }
}
