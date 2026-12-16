import { Body, Controller, Header, HttpCode, Inject, Optional, Post } from "@nestjs/common";
import { ApiBearerAuth, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  type CloudAutomationInput,
  type CloudAutomationRequest,
  cloudAutomationReplySchema,
  cloudAutomationRequestSchema,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";

export const SYNTHETIC_AUTOMATION_MODEL = Symbol("synthetic-automation-model");

export type SyntheticAutomationModel = {
  id: string;
  generate(input: CloudAutomationInput, signal: AbortSignal): Promise<unknown>;
};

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
  @HttpCode(200)
  @Header("Cache-Control", "no-store")
  @ApiBearerAuth()
  @ApiRequestBody(cloudAutomationRequestSchema)
  @ApiResult(
    200,
    "Synthetic Automation question or editable draft",
    cloudAutomationReplySchema,
    true,
  )
  @ApiFailures(400, 401, 403, 409, 413, 415, 429, 503)
  async generate(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: cloudAutomationRequestSchema }) request: CloudAutomationRequest,
  ) {
    if (!this.model) throw new ApiError("UNAVAILABLE");
    if (!request.consent.approved || request.consent.provider !== this.model.id) {
      throw new ApiError("FORBIDDEN");
    }
    if (this.running.has(session.accountId)) throw new ApiError("CONFLICT");
    this.running.add(session.accountId);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 10_000);
    try {
      const timeout = new Promise<never>((_, reject) => {
        controller.signal.addEventListener("abort", () => reject(new ApiError("UNAVAILABLE")), {
          once: true,
        });
      });
      const modelReply = await Promise.race([
        this.model.generate(request.input, controller.signal),
        timeout,
      ]);
      const result = cloudAutomationReplySchema.safeParse(modelReply);
      if (
        !result.success ||
        (request.input.operation === "revise" && result.data.kind !== "draft")
      ) {
        throw new ApiError("UNAVAILABLE");
      }
      return result.data;
    } catch {
      throw new ApiError("UNAVAILABLE");
    } finally {
      clearTimeout(timer);
      this.running.delete(session.accountId);
    }
  }
}
