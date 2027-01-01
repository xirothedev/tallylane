#!/usr/bin/env -S bun
import type { Contract as End } from "../../snapshots/45b428603020de50f3e495d14896c02c1454a38022820bb698f7dce06606bc50/contract";
import endContract from "../../snapshots/45b428603020de50f3e495d14896c02c1454a38022820bb698f7dce06606bc50/contract.json" with { type: "json" };
import type { Contract as Start } from "../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract";
import startContract from "../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract.json" with { type: "json" };
import { Migration, MigrationCLI, col, fn, primaryKey, sql } from "@prisma/orm-postgres/migration";

export default class M extends Migration<Start, End> {
  override readonly startContractJson = startContract;
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.createTable({
        schema: "public",
        table: "AccountAttachment",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("attachmentId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("contents", "text", { notNull: true, codecRef: { codecId: "pg/text@1" } }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "AccountAttachment_pkey" })],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountAttachment",
        index: "AccountAttachment_accountId_attachmentId_key",
        columns: ["accountId", "attachmentId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "AccountAttachment",
        index: "AccountAttachment_accountId_idx",
        columns: ["accountId"],
      }),
      this.addForeignKey({
        schema: "public",
        table: "AccountAttachment",
        foreignKey: {
          name: "AccountAttachment_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
