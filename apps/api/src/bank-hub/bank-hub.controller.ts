import { Controller, Get, Header } from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import { API_ROUTES, bankHubStatusSchema } from "@tallylane/contracts";
import { ApiFailures, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { BankHubPolicy } from "./bank-hub.policy.js";

@Controller()
@ApiTags("Bank Hub")
@ApiBearerAuth()
export class BankHubController {
  constructor(private readonly policy: BankHubPolicy) {}

  @Get(API_ROUTES.bankHubStatus)
  @Header("Cache-Control", "no-store")
  @ApiResult(200, "Feature-flagged Bank Hub status", bankHubStatusSchema, true)
  @ApiFailures(401, 429, 500, 503)
  status(@CurrentSession() session: SessionPrincipal) {
    void session;
    return this.policy.status();
  }
}
