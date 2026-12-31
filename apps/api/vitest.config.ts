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
  },
});
