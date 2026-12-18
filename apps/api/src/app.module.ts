import { createOpenAICompatible } from "@ai-sdk/openai-compatible";
import { AiModule } from "@nestjs/ai";
import { Module, type DynamicModule } from "@nestjs/common";
import { AppController } from "./app.controller.js";
import { AppService } from "./app.service.js";
import { RedactionModule } from "./redaction/redaction.module.js";
import type { ApiClock, ApiConfiguration } from "./configuration.js";
import { InfrastructureModule } from "./infrastructure.module.js";
import { IdentityModule } from "./identity/identity.module.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";
import type { SyntheticAutomationModel } from "./automation/automation-model.js";
import { AUTOMATION_MODEL } from "./automation/llm-automation.provider.js";

@Module({})
export class AppModule {
  static configure(
    config: ApiConfiguration,
    clock: ApiClock,
    cleanup?: SyntheticCleanup,
    automationModel?: SyntheticAutomationModel,
  ): DynamicModule {
    return {
      module: AppModule,
      imports: [
        ...(config.llm
          ? [
              AiModule.forRoot({
                isGlobal: true,
                models: {
                  [AUTOMATION_MODEL]: createOpenAICompatible({
                    name: AUTOMATION_MODEL,
                    baseURL: config.llm.baseUrl,
                    apiKey: config.llm.apiKey,
                    supportsStructuredOutputs: true,
                    includeUsage: true,
                  })(config.llm.model),
                },
              }),
            ]
          : []),
        InfrastructureModule.configure(config, clock),
        RedactionModule,
        IdentityModule.configure(cleanup, automationModel, !!config.llm),
      ],
      controllers: [AppController],
      providers: [AppService],
    };
  }
}
