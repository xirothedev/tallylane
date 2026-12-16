import { Module, type DynamicModule } from "@nestjs/common";
import { AppController } from "./app.controller.js";
import { AppService } from "./app.service.js";
import { RedactionModule } from "./redaction/redaction.module.js";
import type { ApiClock, ApiConfiguration } from "./configuration.js";
import { InfrastructureModule } from "./infrastructure.module.js";
import { IdentityModule } from "./identity/identity.module.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";
import type { SyntheticAutomationModel } from "./automation/cloud-automation.controller.js";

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
        InfrastructureModule.configure(config, clock),
        RedactionModule,
        IdentityModule.configure(cleanup, automationModel),
      ],
      controllers: [AppController],
      providers: [AppService],
    };
  }
}
