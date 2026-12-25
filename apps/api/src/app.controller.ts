import { Controller, Get, Res } from "@nestjs/common";
import type { NodeResponse } from "@nestjs/platform-node";
import { SkipThrottle } from "@nestjs/throttler";
import { API_ROUTES, healthSchema, readySchema, unavailableSchema } from "@tallylane/contracts";
import { AppService } from "./app.service.js";
import { Database } from "./database.js";
import { ApiResult } from "./http/openapi-response.js";
import { Anonymous } from "./identity/access.guard.js";
import { ServingState } from "./http/serving-state.js";

@Controller()
@Anonymous()
@SkipThrottle()
export class AppController {
  constructor(
    private readonly appService: AppService,
    private readonly database: Database,
    private readonly serving: ServingState,
  ) {}

  @Get(API_ROUTES.health)
  @ApiResult(200, "Process is alive", healthSchema)
  health() {
    return this.appService.health();
  }

  @Get(API_ROUTES.ready)
  @ApiResult(200, "Service is ready", readySchema)
  @ApiResult(503, "Service is unavailable", unavailableSchema)
  async ready(@Res({ passthrough: true }) response: NodeResponse) {
    try {
      if (await this.serving.readyForRequests()) {
        await this.database.client.query(
          this.database.client.raw.sql`SELECT 1 AS one`.returnsRow({ one: "pg/int4@1" }).build(),
        );
        if (this.serving.acceptingRequests) return { status: "ready" };
      }
    } catch {
      // Keep dependency details out of the public readiness response.
    }
    response.status(503);
    return { status: "unavailable" };
  }
}
