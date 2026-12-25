import js from "@eslint/js";
import tseslint from "typescript-eslint";

export default tseslint.config(
  {
    ignores: [
      "**/node_modules/**",
      "**/dist/**",
      "**/.turbo/**",
      "apps/ios/**",
      "apps/web/**",
      "apps/api/src/prisma/contract.d.ts",
      "apps/api/migrations/snapshots/**",
      "references/**",
      "Tools/**",
      "docs/**",
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
);
