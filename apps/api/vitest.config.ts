import { defaultExclude, defineConfig } from "vitest/config";

export default defineConfig({
  oxc: {
    decorator: {
      legacy: true,
      emitDecoratorMetadata: true,
    },
  },
  test: {
    exclude: [...defaultExclude, "**/dist/**"],
    // Integration files share one database, and retention runs on each file's own clock.
    fileParallelism: false,
  },
});
