import { AiModule } from "@nestjs/ai";
import { Module, type DynamicModule } from "@nestjs/common";
import { AppController } from "./app.controller.js";
import { AppService } from "./app.service.js";
import { RedactionModule } from "./redaction/redaction.module.js";
import type { ApiClock, ApiConfiguration } from "./configuration.js";
import { InfrastructureModule } from "./infrastructure.module.js";
import { IdentityModule } from "./identity/identity.module.js";
import { AccountDataModule } from "./account-data/account-data.module.js";
import { BankHubModule } from "./bank-hub/bank-hub.module.js";
import { SepayModule } from "./sepay/sepay.module.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";
import type { SyntheticAutomationModel } from "./automation/automation-model.js";
import {
  AUTOMATION_PROVIDER,
  createAutomationLanguageModel,
} from "./automation/llm-automation.provider.js";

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
                  [AUTOMATION_PROVIDER]: createAutomationLanguageModel(config.llm),
                },
              }),
            ]
          : []),
        InfrastructureModule.configure(config, clock),
        RedactionModule,
        IdentityModule.configure(config.behindVercel, cleanup, automationModel, config.llm, config),
        AccountDataModule,
        BankHubModule,
        SepayModule,
      ],
      controllers: [AppController],
      providers: [AppService],
    };
  }
}
