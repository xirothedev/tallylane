import { defineConfig } from "prisma/config";

const directConnection = process.env.DATABASE_URL_UNPOOLED
  ? new URL(process.env.DATABASE_URL_UNPOOLED)
  : undefined;
if (directConnection?.hostname.endsWith(".neon.tech")) {
  directConnection.searchParams.set("sslmode", "require");
  directConnection.searchParams.set("sslaccept", "strict");
  if (!directConnection.searchParams.has("connect_timeout")) {
    directConnection.searchParams.set("connect_timeout", "15");
  }
}

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: { path: "prisma/migrations" },
  datasource: { url: directConnection?.href ?? process.env.DATABASE_URL },
});
