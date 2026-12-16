import "reflect-metadata";
import { StandardSchemaValidationPipe } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { NodeAdapter } from "@nestjs/platform-node";
import { AppModule } from "./app.module.js";
import { readConfiguration, type ApiClock } from "./configuration.js";
import { ApiErrorFilter } from "./http/api-error.filter.js";
import { configureSwagger } from "./http/swagger.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";
import type { SyntheticAutomationModel } from "./automation/cloud-automation.controller.js";
import { createAutomationLLM } from "./automation/llm-automation.provider.js";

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
  const model =
    automationModel ??
    (config.LLM_PROVIDER && config.LLM_API_KEY
      ? createAutomationLLM(config.LLM_API_KEY, config.LLM_MODEL)
      : undefined);
  const adapter = new NodeAdapter();
  const app = await NestFactory.create(
    AppModule.configure(config, clock, cleanup, model),
    adapter,
    {
      abortOnError: false,
      bodyParser: false,
      logger: false,
    },
  );
  app.useBodyParser("json", { limit: "16kb", inflate: false });
  app.useGlobalPipes(new StandardSchemaValidationPipe());
  app.useGlobalFilters(new ApiErrorFilter());
  if (config.SWAGGER_ACCESS_SECRET) configureSwagger(app, config.SWAGGER_ACCESS_SECRET);
  return app;
}
