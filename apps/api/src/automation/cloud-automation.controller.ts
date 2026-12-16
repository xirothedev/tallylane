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
import { AUTOMATION_LLM_TIMEOUT_MS } from "./llm-automation.provider.js";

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
    const model = this.model;
    if (!model) throw new ApiError("UNAVAILABLE");
    if (!request.consent.approved || request.consent.provider !== model.id) {
      throw new ApiError("FORBIDDEN");
    }
    if (this.running.has(session.accountId)) throw new ApiError("CONFLICT");
    this.running.add(session.accountId);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), AUTOMATION_LLM_TIMEOUT_MS);
    const inference = Promise.resolve().then(() =>
      model.generate(request.input, controller.signal),
    );
    const release = () => this.running.delete(session.accountId);
    void inference.then(release, release);
    try {
      const timeout = new Promise<never>((_, reject) => {
        controller.signal.addEventListener("abort", () => reject(new ApiError("UNAVAILABLE")), {
          once: true,
        });
      });
      const modelReply = await Promise.race([inference, timeout]);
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
    }
  }
}
