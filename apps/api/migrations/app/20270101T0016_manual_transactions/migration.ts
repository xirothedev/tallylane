#!/usr/bin/env -S bun
import type { Contract as End } from '../../snapshots/126c4168c37b64163d25c880bbb4f16b2638342f16f2a888bb14a4e9fccc2fe6/contract';
import endContract from '../../snapshots/126c4168c37b64163d25c880bbb4f16b2638342f16f2a888bb14a4e9fccc2fe6/contract.json' with { type: 'json' };
import type { Contract as Start } from '../../snapshots/45b428603020de50f3e495d14896c02c1454a38022820bb698f7dce06606bc50/contract';
import startContract from '../../snapshots/45b428603020de50f3e495d14896c02c1454a38022820bb698f7dce06606bc50/contract.json' with { type: 'json' };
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
        table: 'ManualTransaction',
        columns: [
          col('accountId', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
          col('createdAt', 'timestamptz(3)', {
            notNull: true,
            codecRef: { codecId: 'pg/timestamptz-date@1', typeParams: { precision: 3 } },
          }),
          col('entry', 'jsonb', { notNull: true, codecRef: { codecId: 'pg/jsonb@1' } }),
          col('history', 'jsonb', { notNull: true, codecRef: { codecId: 'pg/jsonb@1' } }),
          col('id', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
          col('revision', 'int4', { notNull: true, codecRef: { codecId: 'pg/int4@1' } }),
          col('transactionId', 'uuid', { notNull: true, codecRef: { codecId: 'pg/uuid@1' } }),
          col('updatedAt', 'timestamptz(3)', {
            notNull: true,
            codecRef: { codecId: 'pg/timestamptz-date@1', typeParams: { precision: 3 } },
          }),
        ],
        constraints: [
          primaryKey(['id'], { name: 'ManualTransaction_pkey' }),
          checkExpression('manual_transaction_revision_positive_011293d4', sql`revision > 0`),
        ],
      }),
      this.createIndex({
        schema: 'public',
        table: 'ManualTransaction',
        index: 'ManualTransaction_accountId_idx',
        columns: ['accountId'],
      }),
      this.createIndex({
        schema: 'public',
        table: 'ManualTransaction',
        index: 'ManualTransaction_accountId_transactionId_key',
        columns: ['accountId', 'transactionId'],
        extras: { unique: true },
      }),
      this.addForeignKey({
        schema: 'public',
        table: 'ManualTransaction',
        foreignKey: {
          name: 'ManualTransaction_accountId_fkey',
          columns: ['accountId'],
          references: { schema: 'public', table: 'AppAccount', columns: ['id'] },
          onDelete: 'cascade',
          onUpdate: 'cascade',
        },
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
