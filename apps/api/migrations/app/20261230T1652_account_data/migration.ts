#!/usr/bin/env -S bun
import type { Contract as Start } from "../../snapshots/251bd76b484574b18e030a432a7b10bcd456332aff25cb481768b03d85b62b08/contract";
import startContract from "../../snapshots/251bd76b484574b18e030a432a7b10bcd456332aff25cb481768b03d85b62b08/contract.json" with { type: "json" };
import type { Contract as End } from "../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract";
import endContract from "../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract.json" with { type: "json" };
import {
  Migration,
  MigrationCLI,
  checkExpression,
  col,
  fn,
  primaryKey,
  sql,
} from "@prisma/orm-postgres/migration";

export default class M extends Migration<Start, End> {
  override readonly startContractJson = startContract;
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.createNativeEnumType({
        schema: "public",
        typeName: "AccountDataType",
        members: ["work", "inbox", "chat", "automation", "memory", "artifact"],
      }),
      this.createTable({
        schema: "public",
        table: "AccountDataChange",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("changedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("deletedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("kind", '"AccountDataType"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "AccountDataType" } },
          }),
          col("payload", "jsonb", { notNull: true, codecRef: { codecId: "pg/jsonb@1" } }),
          col("recordId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("revision", "int4", { notNull: true, codecRef: { codecId: "pg/int4@1" } }),
          col("seq", "BIGSERIAL", { notNull: true, codecRef: { codecId: "pg/int8@1" } }),
        ],
        constraints: [
          primaryKey(["seq"], { name: "AccountDataChange_pkey" }),
          checkExpression("account_data_change_revision_positive_011293d4", sql`revision > 0`),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "AccountRecord",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("deletedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("kind", '"AccountDataType"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "AccountDataType" } },
          }),
          col("payload", "jsonb", { notNull: true, codecRef: { codecId: "pg/jsonb@1" } }),
          col("revision", "int4", { notNull: true, codecRef: { codecId: "pg/int4@1" } }),
          col("updatedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "AccountRecord_pkey" }),
          checkExpression("account_record_revision_positive_011293d4", sql`revision > 0`),
        ],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountDataChange",
        index: "AccountDataChange_accountId_idx",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountDataChange",
        index: "AccountDataChange_accountId_kind_seq_idx",
        columns: ["accountId", "kind", "seq"],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountDataChange",
        index: "AccountDataChange_accountId_seq_idx",
        columns: ["accountId", "seq"],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountRecord",
        index: "AccountRecord_accountId_idx",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountRecord",
        index: "AccountRecord_accountId_kind_updatedAt_id_idx",
        columns: ["accountId", "kind", "updatedAt", "id"],
      }),
      this.addForeignKey({
        schema: "public",
        table: "AccountDataChange",
        foreignKey: {
          name: "AccountDataChange_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "AccountRecord",
        foreignKey: {
          name: "AccountRecord_accountId_fkey",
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
