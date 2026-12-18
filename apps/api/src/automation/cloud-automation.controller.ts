import { Body, Controller, Inject, Optional, Post, Res } from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  cloudAutomationPreviewSchema,
  cloudAutomationReplySchema,
  cloudAutomationRequestSchema,
  cloudAutomationStreamEventSchema,
  type CloudAutomationRequest,
} from "@tallylane/contracts";
import type { Response } from "express";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiStreamResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { SYNTHETIC_AUTOMATION_MODEL, type SyntheticAutomationModel } from "./automation-model.js";

export { SYNTHETIC_AUTOMATION_MODEL };

function event(type: "partial" | "final" | "error", data: unknown) {
  return `event: ${type}\ndata: ${JSON.stringify(data)}\n\n`;
}

@Controller()
@ApiTags("Cloud Automation")
export class CloudAutomationController {
  private readonly running = new Set<string>();

  constructor(
    @Optional()
    @Inject(SYNTHETIC_AUTOMATION_MODEL)
    private readonly model?: SyntheticAutomationModel,
  ) {}

  @Post(API_ROUTES.cloudAutomationDraft)
  @ApiBearerAuth()
  @ApiRequestBody(cloudAutomationRequestSchema)
  @ApiStreamResult("Server-sent partial, final or error events", cloudAutomationStreamEventSchema)
  @ApiFailures(400, 401, 403, 409, 413, 415, 429, 503)
  async generate(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: cloudAutomationRequestSchema }) request: CloudAutomationRequest,
    @Res() response: Response,
  ) {
    const model = this.model;
    if (!model) throw new ApiError("UNAVAILABLE");
    if (!request.consent.approved || request.consent.provider !== model.provider) {
      throw new ApiError("FORBIDDEN");
    }
    if (this.running.has(session.accountId)) throw new ApiError("CONFLICT");
    this.running.add(session.accountId);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), model.timeoutMs ?? 10_000);
    const release = () => this.running.delete(session.accountId);
    response.once("close", () => {
      if (!response.writableEnded) controller.abort();
    });
    response.status(200);
    response.setHeader("Content-Type", "text/event-stream");
    response.setHeader("Cache-Control", "no-store");
    response.setHeader("Connection", "keep-alive");
    response.flushHeaders();
    let settled = false;
    try {
      for await (const chunk of model.stream(request.input, controller.signal)) {
        if (chunk.type === "partial") {
          const reply = cloudAutomationPreviewSchema.safeParse(chunk.reply);
          if (reply.success) {
            response.write(event("partial", { type: "partial", reply: reply.data }));
          }
          continue;
        }
        const reply = cloudAutomationReplySchema.safeParse(chunk.reply);
        if (
          !reply.success ||
          (request.input.operation === "revise" && reply.data.kind !== "draft")
        ) {
          settled = true;
          response.write(event("error", { type: "error", code: "UNAVAILABLE" }));
          break;
        }
        settled = true;
        response.write(event("final", { type: "final", reply: reply.data }));
      }
      if (!settled && !response.writableEnded) {
        response.write(event("error", { type: "error", code: "UNAVAILABLE" }));
      }
    } catch {
      if (!response.writableEnded) {
        response.write(event("error", { type: "error", code: "UNAVAILABLE" }));
      }
    } finally {
      clearTimeout(timer);
      release();
      response.end();
    }
  }
}
