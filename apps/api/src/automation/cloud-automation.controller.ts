import {
  Body,
  Controller,
  Get,
  Header,
  Inject,
  Logger,
  Optional,
  Post,
  Res,
  type OnModuleDestroy,
} from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  cloudAutomationPreviewSchema,
  cloudAutomationProviderSchema,
  cloudAutomationReplySchema,
  cloudAutomationRequestSchema,
  cloudAutomationStreamEventSchema,
  type CloudAutomationRequest,
} from "@tallylane/contracts";
import type { ServerResponse } from "node:http";
import { ApiError } from "../http/api-error.filter.js";
import {
  ApiFailures,
  ApiRequestBody,
  ApiResult,
  ApiStreamResult,
} from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { SYNTHETIC_AUTOMATION_MODEL, type SyntheticAutomationModel } from "./automation-model.js";

type StreamEvent = { type: "partial" | "final" | "error"; [key: string]: unknown };

function event(data: StreamEvent) {
  return `event: ${data.type}\ndata: ${JSON.stringify(data)}\n\n`;
}

@Controller()
@ApiTags("Cloud Automation")
export class CloudAutomationController implements OnModuleDestroy {
  private readonly logger = new Logger(CloudAutomationController.name);
  private readonly running = new Set<string>();
  private readonly active = new Set<AbortController>();

  constructor(
    @Optional()
    @Inject(SYNTHETIC_AUTOMATION_MODEL)
    private readonly model?: SyntheticAutomationModel,
  ) {}

  onModuleDestroy() {
    for (const controller of this.active) controller.abort();
    this.active.clear();
  }

  @Get(API_ROUTES.cloudAutomationProvider)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiResult(200, "Provider that receives approved text", cloudAutomationProviderSchema, true)
  @ApiFailures(400, 401, 429, 503)
  provider() {
    if (!this.model) throw new ApiError("UNAVAILABLE");
    return this.model.disclosure;
  }

  @Post(API_ROUTES.cloudAutomationDraft)
  @ApiBearerAuth()
  @ApiRequestBody(cloudAutomationRequestSchema)
  @ApiStreamResult("Server-sent partial, final or error events", cloudAutomationStreamEventSchema)
  @ApiFailures(400, 401, 403, 409, 413, 415, 429, 503)
  async generate(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: cloudAutomationRequestSchema }) request: CloudAutomationRequest,
    @Res() response: ServerResponse,
  ) {
    const model = this.model;
    if (!model) throw new ApiError("UNAVAILABLE");
    const { approved, provider } = request.consent;
    if (
      !approved ||
      provider.name !== model.disclosure.name ||
      provider.host !== model.disclosure.host
    ) {
      throw new ApiError("FORBIDDEN");
    }
    if (this.running.has(session.accountId)) throw new ApiError("CONFLICT");
    this.running.add(session.accountId);
    const controller = new AbortController();
    this.active.add(controller);
    const timer = setTimeout(() => controller.abort(), model.timeoutMs ?? 10_000);
    const release = () => this.running.delete(session.accountId);
    let closed = false;
    response.once("close", () => {
      closed = true;
      controller.abort();
    });
    const unavailable = () => {
      if (!closed && !response.writableEnded && !response.destroyed) {
        response.write(event({ type: "error", code: "UNAVAILABLE" }));
      }
    };
    response.statusCode = 200;
    response.setHeader("Content-Type", "text/event-stream");
    response.setHeader("Cache-Control", "no-store");
    response.setHeader("Connection", "keep-alive");
    response.flushHeaders();
    let settled = false;
    try {
      for await (const chunk of model.stream(request.input, controller.signal)) {
        if (chunk.type === "partial") {
          const reply = cloudAutomationPreviewSchema.safeParse(chunk.reply);
          if (reply.success) response.write(event({ type: "partial", reply: reply.data }));
          continue;
        }
        const reply = cloudAutomationReplySchema.safeParse(chunk.reply);
        if (
          !reply.success ||
          (request.input.operation === "revise" && reply.data.kind !== "draft")
        ) {
          settled = true;
          unavailable();
          break;
        }
        settled = true;
        response.write(event({ type: "final", reply: reply.data }));
      }
      if (!settled) unavailable();
    } catch (error) {
      this.logger.warn(error instanceof Error ? error.message : "Automation stream failed");
      unavailable();
    } finally {
      clearTimeout(timer);
      this.active.delete(controller);
      release();
      if (!response.writableEnded) response.end();
    }
  }
}
