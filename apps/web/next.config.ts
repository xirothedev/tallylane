import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  output: "export",
  // CI runs a dedicated typecheck step, so next build does not repeat tsc.
  // The filesystem cache flush only pays off on a local, persistent checkout.
  typescript: { ignoreBuildErrors: Boolean(process.env.CI) },
  experimental: {
    globalNotFound: true,
    turbopackFileSystemCacheForBuild: !process.env.CI,
  },
  reactCompiler: true,
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
