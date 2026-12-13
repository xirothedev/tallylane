import { Global, Module, type DynamicModule } from "@nestjs/common";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "./configuration.js";
import { Database } from "./database.js";

@Global()
@Module({})
export class InfrastructureModule {
  static configure(config: ApiConfiguration, clock: ApiClock): DynamicModule {
    return {
      module: InfrastructureModule,
      providers: [
        { provide: API_CONFIGURATION, useValue: config },
        { provide: API_CLOCK, useValue: clock },
        Database,
      ],
      exports: [API_CONFIGURATION, API_CLOCK, Database],
    };
  }
}
