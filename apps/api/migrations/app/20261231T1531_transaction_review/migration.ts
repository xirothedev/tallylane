#!/usr/bin/env -S bun
import type { Contract as Start } from '../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract';
import startContract from '../../snapshots/69c785820df086a9c7cacd40f94d9bbcb6f28d31f52ff9dda931945bb4b6da93/contract.json' with { type: 'json' };
import type { Contract as End } from '../../snapshots/e228205e17551ab9ee9143c70305473fe4cc728264b4475e199efad898b33f8d/contract';
import endContract from '../../snapshots/e228205e17551ab9ee9143c70305473fe4cc728264b4475e199efad898b33f8d/contract.json' with { type: 'json' };
import {
  Migration,
  MigrationCLI,
  checkExpression,
  col,
  primaryKey,
  sql,
} from '@prisma/orm-postgres/migration';

export default class M extends Migration<Start, End> {
  override readonly startContractJson = startContract;
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.createTable({
        schema: 'public',
        table: 'TransactionReview',
        columns: [
          col('accountId', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
          col('createdAt', 'timestamptz(3)', {
            notNull: true,
            codecRef: { codecId: 'pg/timestamptz-date@1', typeParams: { precision: 3 } },
          }),
          col('decision', 'character varying(32)', {
            codecRef: { codecId: 'sql/varchar@1', typeParams: { length: 32 } },
          }),
          col('id', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
          col('revision', 'int4', { notNull: true, codecRef: { codecId: 'pg/int4@1' } }),
          col('transactionId', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
        ],
        constraints: [
          primaryKey(['id'], { name: 'TransactionReview_pkey' }),
          checkExpression(
            'transaction_review_decision_dd335e6d',
            sql`decision IS NULL OR decision IN ('expense', 'income', 'internal_transfer', 'refund', 'duplicate')`,
          ),
          checkExpression('transaction_review_revision_positive_011293d4', sql`revision > 0`),
        ],
      }),
      this.createIndex({
        schema: 'public',
        table: 'TransactionReview',
        index: 'TransactionReview_accountId_idx',
        columns: ['accountId'],
      }),
      this.createIndex({
        schema: 'public',
        table: 'TransactionReview',
        index: 'TransactionReview_transactionId_idx_d3180832',
        columns: ['transactionId'],
      }),
      this.createIndex({
        schema: 'public',
        table: 'TransactionReview',
        index: 'TransactionReview_transactionId_revision_key',
        columns: ['transactionId', 'revision'],
        extras: { unique: true },
      }),
      this.addForeignKey({
        schema: 'public',
        table: 'TransactionReview',
        foreignKey: {
          name: 'TransactionReview_accountId_fkey',
          columns: ['accountId'],
          references: { schema: 'public', table: 'AppAccount', columns: ['id'] },
          onDelete: 'cascade',
          onUpdate: 'cascade',
        },
      }),
      this.addForeignKey({
        schema: 'public',
        table: 'TransactionReview',
        foreignKey: {
          name: 'TransactionReview_transactionId_fkey',
          columns: ['transactionId'],
          references: { schema: 'public', table: 'LedgerTransaction', columns: ['id'] },
          onDelete: 'cascade',
          onUpdate: 'cascade',
        },
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
