import { Body, Controller, Get, HttpCode, Post } from "@nestjs/common";
import { Anonymous } from "../identity/access.guard.js";
import { SepayService, type SepayWebhookPayload } from "./sepay.service.js";

@Controller()
export class SepayController {
  constructor(private readonly sepay: SepayService) {}

  @Post("v1/webhooks/sepay")
  @Anonymous()
  @HttpCode(200)
  async webhook(@Body() body: SepayWebhookPayload) {
    // SePay expects 200/201 + {"success":true}. Auth verification is handled by
    // deployment config (shared secret / allowlist) and must stay server-side.
    const result = await this.sepay.ingest(body ?? {});
    return { success: true, ...result };
  }

  @Get("v1/sepay/transactions")
  async list() {
    const transactions = (await this.sepay.list()).map((tx) => ({
      ...tx,
      amountMinorUnits: tx.amountMinorUnits == null ? null : tx.amountMinorUnits.toString(),
    }));
    return { transactions };
  }
}
