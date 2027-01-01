#!/usr/bin/env -S bun
import type { Contract as End } from "../../snapshots/251bd76b484574b18e030a432a7b10bcd456332aff25cb481768b03d85b62b08/contract";
import endContract from "../../snapshots/251bd76b484574b18e030a432a7b10bcd456332aff25cb481768b03d85b62b08/contract.json" with { type: "json" };
import type { Contract as Start } from "../../snapshots/bb9cc9f3d6227dabb1fd3707225eaec95292a286aab3944a72fb0c731d073ef4/contract";
import startContract from "../../snapshots/bb9cc9f3d6227dabb1fd3707225eaec95292a286aab3944a72fb0c731d073ef4/contract.json" with { type: "json" };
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
        typeName: "TransactionDirection",
        members: ["in", "out"],
      }),
      this.createTable({
        schema: "public",
        table: "LedgerTransaction",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("accountNumber", "character varying(64)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
          col("accumulatedMinorUnits", "int8", { codecRef: { codecId: "pg/int8@1" } }),
          col("amountMinorUnits", "int8", { codecRef: { codecId: "pg/int8@1" } }),
          col("bankCode", "character varying(128)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 128 } },
          }),
          col("bankReferenceKey", "character varying(512)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 512 } },
          }),
          col("content", "text", { codecRef: { codecId: "pg/text@1" } }),
          col("currency", "character varying(3)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 3 } },
          }),
          col("description", "text", { codecRef: { codecId: "pg/text@1" } }),
          col("direction", '"TransactionDirection"', {
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "TransactionDirection" } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("occurredAt", "character varying(64)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
          col("possibleDuplicateOfId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("possibleDuplicateReason", "character varying(32)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("provider", "character varying(32)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("providerTransactionId", "character varying(255)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
          col("receivedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("referenceCode", "character varying(128)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 128 } },
          }),
          col("seq", "BIGSERIAL", { notNull: true, codecRef: { codecId: "pg/int8@1" } }),
          col("subAccount", "character varying(64)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "LedgerTransaction_pkey" }),
          checkExpression(
            "ledger_transaction_amount_non_negative_01dc83a5",
            sql`"amountMinorUnits" IS NULL OR "amountMinorUnits" >= 0`,
          ),
          checkExpression(
            "ledger_transaction_bank_key_non_empty_12c38bad",
            sql`"bankReferenceKey" IS NULL OR "bankReferenceKey" <> ''`,
          ),
          checkExpression(
            "ledger_transaction_duplicate_flag_833e5f87",
            sql`provider <> '' AND (("possibleDuplicateOfId" IS NULL) = ("possibleDuplicateReason" IS NULL))`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "SepayConnection",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("apiKeyHash", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("label", "character varying(80)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 80 } },
          }),
          col("lastWebhookAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("revokedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("rotatedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("webhookTokenHash", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "SepayConnection_pkey" }),
          checkExpression(
            "sepay_connection_credentials_886086ea",
            sql`label <> '' AND "webhookTokenHash" <> '' AND "apiKeyHash" <> ''`,
          ),
          checkExpression(
            "sepay_connection_revocation_order_2a5746b4",
            sql`"revokedAt" IS NULL OR "revokedAt" >= "createdAt"`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "TransactionEvidence",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("connectionId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("matchReason", "character varying(32)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("provider", "character varying(32)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("providerTransactionId", "character varying(255)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
          col("rawPayload", "jsonb", { notNull: true, codecRef: { codecId: "pg/jsonb@1" } }),
          col("receivedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("transactionId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [
          primaryKey(["id"], { name: "TransactionEvidence_pkey" }),
          checkExpression(
            "transaction_evidence_non_empty_3bdeed3c",
            sql`provider <> '' AND "matchReason" <> ''`,
          ),
        ],
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_bankReferenceKey_key_2aa87d21",
        columns: ["accountId", "bankReferenceKey"],
        extras: { where: sql`"bankReferenceKey" IS NOT NULL`, unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_idx_cbfb3085",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_provider_providerTransactionId_key",
        columns: ["accountId", "provider", "providerTransactionId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_accountId_receivedAt_id_idx",
        columns: ["accountId", "receivedAt", "id"],
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_duplicate_candidates_idx",
        columns: ["accountId", "direction", "amountMinorUnits"],
      }),
      this.createIndex({
        schema: "public",
        table: "LedgerTransaction",
        index: "LedgerTransaction_seq_key",
        columns: ["seq"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "SepayConnection",
        index: "SepayConnection_accountId_createdAt_idx",
        columns: ["accountId", "createdAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "SepayConnection",
        index: "SepayConnection_accountId_idx_cbfb3085",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "SepayConnection",
        index: "SepayConnection_apiKeyHash_key",
        columns: ["apiKeyHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "SepayConnection",
        index: "SepayConnection_webhookTokenHash_key",
        columns: ["webhookTokenHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_accountId_idx_cbfb3085",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_accountId_provider_tx_key",
        columns: ["accountId", "provider", "providerTransactionId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_connectionId_idx_b3eeb6ac",
        columns: ["connectionId"],
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_connectionId_providerTransactionId_idx",
        columns: ["connectionId", "providerTransactionId"],
      }),
      this.createIndex({
        schema: "public",
        table: "TransactionEvidence",
        index: "TransactionEvidence_transactionId_idx",
        columns: ["transactionId"],
      }),
      this.addForeignKey({
        schema: "public",
        table: "LedgerTransaction",
        foreignKey: {
          name: "LedgerTransaction_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "SepayConnection",
        foreignKey: {
          name: "SepayConnection_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "TransactionEvidence",
        foreignKey: {
          name: "TransactionEvidence_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "TransactionEvidence",
        foreignKey: {
          name: "TransactionEvidence_connectionId_fkey",
          columns: ["connectionId"],
          references: { schema: "public", table: "SepayConnection", columns: ["id"] },
          onDelete: "setNull",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "TransactionEvidence",
        foreignKey: {
          name: "TransactionEvidence_transactionId_fkey",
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
