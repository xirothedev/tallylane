import { Inject, Injectable, type OnApplicationShutdown } from "@nestjs/common";
import { PrismaPg } from "@prisma/adapter-pg";
import { API_CONFIGURATION, type ApiConfiguration } from "./configuration.js";
import { Prisma, PrismaClient } from "./generated/prisma/client.js";

function quoteIdentifier(identifier: string) {
  return `"${identifier.replaceAll('"', '""')}"`;
}

@Injectable()
export class Database extends PrismaClient implements OnApplicationShutdown {
  private readonly schema: string;

  constructor(@Inject(API_CONFIGURATION) config: ApiConfiguration) {
    const schema = new URL(config.DATABASE_URL).searchParams.get("schema") ?? "public";
    super({
      adapter: new PrismaPg(
        {
          connectionString: config.DATABASE_URL,
          ...(config.DATABASE_CA_PEM && {
            ssl: { ca: config.DATABASE_CA_PEM, rejectUnauthorized: true },
          }),
          ...(!config.local && { max: 2, idleTimeoutMillis: 5_000 }),
          connectionTimeoutMillis: 1_500,
          query_timeout: 1_500,
        },
        { schema },
      ),
    });
    this.schema = schema;
  }

  table(name: string) {
    return Prisma.raw(`${quoteIdentifier(this.schema)}.${quoteIdentifier(name)}`);
  }

  async onApplicationShutdown() {
    await this.$disconnect();
  }
}
