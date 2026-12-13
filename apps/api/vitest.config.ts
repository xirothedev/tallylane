import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

export default defineConfig({
  resolve: {
    alias: [
      {
        find: /^@prisma\/client$/,
        replacement: fileURLToPath(new URL("./src/generated/prisma/client.ts", import.meta.url)),
      },
    ],
  },
});
