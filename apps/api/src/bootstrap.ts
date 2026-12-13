import "reflect-metadata";
import { StandardSchemaValidationPipe } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { NodeAdapter } from "@nestjs/platform-node";
import { AppModule } from "./app.module.js";
import { readConfiguration, type ApiClock } from "./configuration.js";
import { ApiErrorFilter } from "./http/api-error.filter.js";
import { configureSwagger } from "./http/swagger.js";

import type { SyntheticCleanup } from "./deletion/deletion-worker.js";

export async function createApi(
  environment: NodeJS.ProcessEnv,
  clock: ApiClock = () => new Date(),
  cleanup?: SyntheticCleanup,
) {
  const config = readConfiguration(environment);
  const adapter = new NodeAdapter();
  const app = await NestFactory.create(AppModule.configure(config, clock, cleanup), adapter, {
    abortOnError: false,
    bodyParser: false,
    logger: false,
  });
  app.useBodyParser("json", { limit: "16kb", inflate: false });
  app.useGlobalPipes(new StandardSchemaValidationPipe());
  app.useGlobalFilters(new ApiErrorFilter());
  if (config.SWAGGER_ACCESS_SECRET) configureSwagger(app, config.SWAGGER_ACCESS_SECRET);
  return app;
}
