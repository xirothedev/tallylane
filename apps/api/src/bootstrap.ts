import "reflect-metadata";
import { DEFAULT_BODY_LIMIT, jsonUnder, LARGER_BODY_LIMITS } from "./http/body-limits.js";
import { StandardSchemaValidationPipe } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { NodeAdapter } from "@nestjs/platform-node";
import { AppModule } from "./app.module.js";
import { readConfiguration, type ApiClock } from "./configuration.js";
import { ApiErrorFilter } from "./http/api-error.filter.js";
import { configureSwagger } from "./http/swagger.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";
import type { SyntheticAutomationModel } from "./automation/automation-model.js";

export async function createApi(
  environment: NodeJS.ProcessEnv,
  clock: ApiClock = () => new Date(),
  cleanup?: SyntheticCleanup,
  automationModel?: SyntheticAutomationModel,
) {
  const config = readConfiguration(environment);
  if (automationModel && (config.API_ENV !== "test" || !config.SYNTHETIC_PROOF_SECRET)) {
    throw new Error("Synthetic Automation inference requires local test authentication");
  }

  const adapter = new NodeAdapter({
    trustProxy: config.trustedProxies.length > 0 && config.trustedProxies,
  });
  const app = await NestFactory.create(
    AppModule.configure(config, clock, cleanup, automationModel),
    adapter,
    {
      abortOnError: false,
      bodyParser: false,
      logger: false,
    },
  );
  // The first matching parser reads the body; the default skips a body already read.
  for (const { prefix, limit } of LARGER_BODY_LIMITS) {
    app.useBodyParser("json", { limit, inflate: false, type: jsonUnder(prefix) });
  }
  app.useBodyParser("json", { limit: DEFAULT_BODY_LIMIT, inflate: false });
  app.useGlobalPipes(new StandardSchemaValidationPipe());
  app.useGlobalFilters(new ApiErrorFilter());
  if (config.SWAGGER_ACCESS_SECRET) configureSwagger(app, config.SWAGGER_ACCESS_SECRET);
  return app;
}
