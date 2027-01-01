#!/usr/bin/env -S bun
import type { Contract as Start } from "../../snapshots/126c4168c37b64163d25c880bbb4f16b2638342f16f2a888bb14a4e9fccc2fe6/contract";
import startContract from "../../snapshots/126c4168c37b64163d25c880bbb4f16b2638342f16f2a888bb14a4e9fccc2fe6/contract.json" with { type: "json" };
import type { Contract as End } from "../../snapshots/962303fc5d3b73db5751826a120ffa2493025720c5c92647b443d3e8e8b71f83/contract";
import endContract from "../../snapshots/962303fc5d3b73db5751826a120ffa2493025720c5c92647b443d3e8e8b71f83/contract.json" with { type: "json" };
import {
  Migration,
  MigrationCLI,
  checkExpression,
  col,
  primaryKey,
  sql,
} from "@prisma/orm-postgres/migration";

export default class M extends Migration<Start, End> {
  override readonly startContractJson = startContract;
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.dropIndex({
        schema: "public",
        table: "AccountDataChange",
        index: "AccountDataChange_accountId_idx",
      }),
      this.dropIndex({
        schema: "public",
        table: "AccountRecord",
        index: "AccountRecord_accountId_idx",
      }),
      this.dropIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_idx_cbfb3085",
      }),
      this.dropIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_receivedAt_id_idx",
      }),
      this.dropIndex({
        schema: "public",
        table: "SepayConnection",
        index: "SepayConnection_accountId_idx_cbfb3085",
      }),
      this.dropIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_accountId_idx_cbfb3085",
      }),
      this.dropIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_connectionId_idx_b3eeb6ac",
      }),
      this.createTable({
        schema: "public",
        table: "TransactionReview",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("decision", "character varying(32)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("revision", "int4", { notNull: true, codecRef: { codecId: "pg/int4@1" } }),
          col("transactionId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [
          primaryKey(["id"], { name: "TransactionReview_pkey" }),
          checkExpression(
            "transaction_review_decision_dd335e6d",
            sql`decision IS NULL OR decision IN ('expense', 'income', 'internal_transfer', 'refund', 'duplicate')`,
          ),
          checkExpression("transaction_review_revision_positive_011293d4", sql`revision > 0`),
        ],
      }),
      this.createIndex({
        schema: "public",
        table: "AccountDataChange",
        index: "AccountDataChange_accountId_recordId_idx",
        columns: ["accountId", "recordId"],
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_referenceCode_idx_18de4516",
        columns: ["accountId", "referenceCode"],
        extras: { where: sql`"referenceCode" IS NOT NULL` },
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_seq_idx",
        columns: ["accountId", "seq"],
      }),
      this.createIndex({
        schema: "public",
        table: "PendingSignInLink",
        index: "PendingSignInLink_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionReview",
        index: "TransactionReview_accountId_idx",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionReview",
        index: "TransactionReview_transactionId_revision_key",
        columns: ["transactionId", "revision"],
        extras: { unique: true },
      }),
      this.addForeignKey({
        schema: "public",
        table: "TransactionReview",
        foreignKey: {
          name: "TransactionReview_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "TransactionReview",
        foreignKey: {
          name: "TransactionReview_transactionId_fkey",
          columns: ["transactionId"],
          references: { schema: "public", table: "LedgerTransaction", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
