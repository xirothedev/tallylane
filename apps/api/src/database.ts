import { Inject, Injectable, type OnApplicationShutdown } from "@nestjs/common";
import { PrismaPg } from "@prisma/adapter-pg";
import { API_CONFIGURATION, type ApiConfiguration } from "./configuration.js";
import { PrismaClient } from "./generated/prisma/client.js";

@Injectable()
export class Database extends PrismaClient implements OnApplicationShutdown {
  constructor(@Inject(API_CONFIGURATION) config: ApiConfiguration) {
    const schema = new URL(config.DATABASE_URL).searchParams.get("schema") ?? "public";
    super({
      adapter: new PrismaPg(
        {
          connectionString: config.DATABASE_URL,
          connectionTimeoutMillis: 1_500,
          query_timeout: 1_500,
        },
        { schema },
      ),
    });
  }

  async onApplicationShutdown() {
    await this.$disconnect();
  }
}
