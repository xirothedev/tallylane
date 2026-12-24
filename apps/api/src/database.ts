import { Inject, Injectable, type OnApplicationShutdown } from "@nestjs/common";
import { Pool } from "pg";
import postgres from "@prisma/orm-postgres/runtime";
import { contractFromJson } from "@prisma/orm-postgres/static";
import { API_CONFIGURATION, type ApiConfiguration } from "./configuration.js";
import contractJson from "./prisma/contract.json" with { type: "json" };
import type { Contract } from "./prisma/contract.d.js";

export const contract = contractFromJson<Contract>(contractJson);

function createClient(config: ApiConfiguration) {
  if (config.DATABASE_CA_PEM) {
    const pool = new Pool({
      connectionString: config.DATABASE_URL,
      ssl: { ca: config.DATABASE_CA_PEM, rejectUnauthorized: true },
      max: config.local ? 10 : 2,
      idleTimeoutMillis: config.local ? 10_000 : 5_000,
      connectionTimeoutMillis: 1_500,
      query_timeout: 1_500,
    });
    return postgres({ contract, pg: pool });
  }
  return postgres({
    contract,
    url: config.DATABASE_URL,
    poolOptions: {
      max: config.local ? 10 : 2,
      idleTimeoutMillis: config.local ? 10_000 : 5_000,
      connectionTimeoutMillis: 1_500,
    },
  });
}

export type Client = ReturnType<typeof createClient>;

@Injectable()
export class Database implements OnApplicationShutdown {
  readonly client: Client;
  readonly orm: Client["orm"];
  readonly transaction: Client["transaction"];

  constructor(@Inject(API_CONFIGURATION) config: ApiConfiguration) {
    this.client = createClient(config);
    this.orm = this.client.orm;
    this.transaction = this.client.transaction;
  }

  async onApplicationShutdown() {
    await this.client.close();
  }
}
