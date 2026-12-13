import "reflect-metadata";
import { StandardSchemaValidationPipe } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { NodeAdapter } from "@nestjs/platform-node";
import { AppModule } from "./app.module.js";
import { readConfiguration, type ApiClock } from "./configuration.js";
import { ApiErrorFilter } from "./http/api-error.filter.js";

export async function createApi(
  environment: NodeJS.ProcessEnv,
  clock: ApiClock = () => new Date(),
) {
  const config = readConfiguration(environment);
  const adapter = new NodeAdapter();
  const app = await NestFactory.create(AppModule.configure(config, clock), adapter, {
    abortOnError: false,
    bodyParser: false,
    logger: false,
    return503OnClosing: true,
  });
  app.useBodyParser("json", { limit: "16kb", inflate: false });
  app.useGlobalPipes(new StandardSchemaValidationPipe());
  app.useGlobalFilters(new ApiErrorFilter());
  return app;
}
