import { Module, type DynamicModule } from "@nestjs/common";
import { AppController } from "./app.controller.js";
import { AppService } from "./app.service.js";
import { RedactionModule } from "./redaction/redaction.module.js";
import type { ApiClock, ApiConfiguration } from "./configuration.js";
import { InfrastructureModule } from "./infrastructure.module.js";
import { IdentityModule } from "./identity/identity.module.js";

@Module({})
export class AppModule {
  static configure(config: ApiConfiguration, clock: ApiClock): DynamicModule {
    return {
      module: AppModule,
      imports: [InfrastructureModule.configure(config, clock), RedactionModule, IdentityModule],
      controllers: [AppController],
      providers: [AppService],
    };
  }
}
