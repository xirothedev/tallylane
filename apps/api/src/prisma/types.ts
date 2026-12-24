import type { db } from "./db.js";
import type { Models } from "./contract.d.js";

export type PrismaDb = typeof db;
export type TransactionClient = Parameters<Parameters<typeof db.transaction>[0]>[0];
export type OrmClient = PrismaDb["orm"];
export type TransactionOrm = TransactionClient["orm"];
export type JsonValue = unknown;

export type { Models };
