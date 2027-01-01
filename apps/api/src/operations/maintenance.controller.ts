import { Body, Controller, Get, Headers, HttpCode, Inject, Post } from "@nestjs/common";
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
    this.authorize(authorization, this.config.MAINTENANCE_SERVICE_SECRET);
    if (!empty.safeParse(body).success) throw new ApiError("INVALID_REQUEST");
    await this.run(false);
  }

  /** Vercel Cron calls with GET and the project's `CRON_SECRET`. */
  @Anonymous()
  @Get("/internal/maintenance")
  @HttpCode(204)
  async scheduled(@Headers("authorization") authorization: string | undefined) {
    this.authorize(authorization, this.config.CRON_SECRET);
    await this.run(true);
  }

  private authorize(authorization: string | undefined, secret: string | undefined) {
    if (
      !secret ||
      !authorization ||
      !timingSafeEqual(hash(authorization), hash(`Bearer ${secret}`))
    ) {
      throw new ApiError("UNAUTHORIZED");
    }
  }

  /** Only the daily schedule revives exhausted steps; other callers may run far more often. */
  private async run(retryFailed: boolean) {
    // Independent, so a failing retention batch cannot postpone account deletion.
    const results = await Promise.allSettled([
      (retryFailed ? this.deletion.requeueFailed() : Promise.resolve()).then(() =>
        this.deletion.drain(),
      ),
      this.retention.purge(),
    ]);
    const failed = results.find((result) => result.status === "rejected");
    if (failed) throw failed.reason;
  }
}
