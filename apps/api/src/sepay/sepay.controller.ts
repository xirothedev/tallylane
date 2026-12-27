import { Body, Controller, Get, Headers, HttpCode, Post } from "@nestjs/common";
import { ApiError } from "../http/api-error.filter.js";
import { Anonymous } from "../identity/access.guard.js";
import { SepayService, type SepayWebhookPayload } from "./sepay.service.js";

function webhookSecret(headers: Record<string, string | string[] | undefined>): string | null {
  const auth = headers["authorization"];
  const value = Array.isArray(auth) ? auth[0] : auth;
  if (value) {
    const match = value.match(/^Apikey\s+(.+)$/i);
    if (match?.[1]) return match[1].trim();
  }
  const custom = headers["x-sepay-webhook-secret"];
  const raw = Array.isArray(custom) ? custom[0] : custom;
  return raw?.trim() || null;
}

@Controller()
export class SepayController {
  constructor(private readonly sepay: SepayService) {}

  @Post("v1/webhooks/sepay")
  @Anonymous()
  @HttpCode(200)
  async webhook(@Body() body: SepayWebhookPayload, @Headers() headers: Record<string, string | string[] | undefined>) {
    // SePay expects 200/201 + {"success":true}. Secret stays server-side.
    const expected = process.env.SEPAY_WEBHOOK_SECRET?.trim();
    if (expected) {
      const provided = webhookSecret(headers);
      if (!provided || provided !== expected) throw new ApiError("UNAUTHORIZED");
    }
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
