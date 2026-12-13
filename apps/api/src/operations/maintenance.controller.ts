import { Body, Controller, Headers, HttpCode, Inject, Post } from "@nestjs/common";
import { ApiExcludeController } from "@nestjs/swagger";
import { createHash, timingSafeEqual } from "node:crypto";
import { z } from "zod";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { DeletionWorker } from "../deletion/deletion-worker.js";
import { ApiError } from "../http/api-error.filter.js";
import { Anonymous } from "../identity/access.guard.js";
import { SupportRetention } from "../support/support-retention.js";

const empty = z.strictObject({});
const hash = (input: string) => createHash("sha256").update(input).digest();

@Controller()
@ApiExcludeController()
export class MaintenanceController {
  constructor(
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    private readonly retention: SupportRetention,
    private readonly deletion: DeletionWorker,
  ) {}

  @Anonymous()
  @Post("/internal/maintenance")
  @HttpCode(204)
  async maintain(
    @Headers("authorization") authorization: string | undefined,
    @Body() body: unknown,
  ) {
    const secret = this.config.MAINTENANCE_SERVICE_SECRET;
    if (
      !secret ||
      !authorization ||
      !timingSafeEqual(hash(authorization), hash(`Bearer ${secret}`))
    ) {
      throw new ApiError("UNAUTHORIZED");
    }
    if (!empty.safeParse(body).success) throw new ApiError("INVALID_REQUEST");
    await this.retention.purge();
    if (this.config.SYNTHETIC_PROOF_SECRET) await this.deletion.runOne();
  }
}
