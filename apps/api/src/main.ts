// The Vercel NestJS builder detects the framework at the HTTP entrypoint.
import "@nestjs/core";
// Trace the tslib export selected by Bun for Nest's ESM imports.
import "tslib/modules/index.js";
import { createApi } from "./bootstrap.js";
import { API_CONFIGURATION, type ApiConfiguration } from "./configuration.js";

let app: Awaited<ReturnType<typeof createApi>> | undefined;
try {
  app = await createApi(process.env);
  const config = app.get<ApiConfiguration>(API_CONFIGURATION);
  app.enableShutdownHooks();
  await app.listen(config.PORT, config.local ? "127.0.0.1" : "0.0.0.0");
  console.log(
    JSON.stringify({ event: "api_listening", port: Number(new URL(await app.getUrl()).port) }),
  );
} catch {
  console.error(JSON.stringify({ event: "api_startup_failed" }));
  process.exitCode = 1;
  await app?.close().catch(() => undefined);
}
