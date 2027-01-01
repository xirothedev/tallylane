#!/usr/bin/env -S bun
import type { Contract as End } from "../../snapshots/23b15285805aa8a3fea0b1b574ff92866a44344c22641ba1f2ffc5602862d751/contract";
import endContract from "../../snapshots/23b15285805aa8a3fea0b1b574ff92866a44344c22641ba1f2ffc5602862d751/contract.json" with { type: "json" };
import type { Contract as Start } from "../../snapshots/e228205e17551ab9ee9143c70305473fe4cc728264b4475e199efad898b33f8d/contract";
import startContract from "../../snapshots/e228205e17551ab9ee9143c70305473fe4cc728264b4475e199efad898b33f8d/contract.json" with { type: "json" };
import { Migration, MigrationCLI, sql } from "@prisma/orm-postgres/migration";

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
      this.dropIndex({
        schema: "public",
        table: "TransactionReview",
        index: "TransactionReview_transactionId_idx_d3180832",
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
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
