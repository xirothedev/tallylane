import { Inject, Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Contract, Models } from "../prisma/contract.d.js";
type HostedVersion = Scalars<Models.public_HostedVersion>;
import type { PostgresClient, PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import { syncChangeSchema, type SyncKind } from "@tallylane/contracts";
import { createHash } from "node:crypto";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { requireCurrentSession } from "../identity/protected-proofs.js";
import { EncryptedObjectStore, writeLease } from "./encrypted-object-store.js";

type RecordKey = { id: string; kind: SyncKind };
const formatChange = ({ id, recordId, kind, revision, state, resolvesId }: HostedVersion) =>
  syncChangeSchema.parse({
    id,
    recordId,
    kind,
    revision,
    state,
    ...(resolvesId && { resolves: resolvesId }),
  });
const objectKey = ({ accountId, id }: Pick<HostedVersion, "accountId" | "id">) =>
  `v1/${accountId}/${id}`;

@Injectable()
export class HostedSyncService {
  constructor(
    private readonly db: Database,
    private readonly objects: EncryptedObjectStore,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async enable(session: SessionPrincipal) {
    this.objects.requireEnabled();
    return retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      const sync = await tx.orm.public.HostedSync.upsert({
        create: { accountId: session.accountId },
        update: {},
      });
      return { enabled: true, revision: sync.revision };
    });
  }

  async status(session: SessionPrincipal) {
    const sync = await this.db.orm.public.HostedSync.select("revision")
      .where({ accountId: session.accountId })
      .first();
    return { enabled: !!sync, revision: sync?.revision ?? 0 };
  }

  async feed(session: SessionPrincipal, after: number) {
    return retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      await this.requireSync(tx.orm, session);
      const versions = await tx.orm.public.HostedVersion.where({ accountId: session.accountId })
        .where((v) => v.revision.gt(after))
        .orderBy((v) => v.revision.asc())
        .limit(100)
        .all();
      const items = versions.map(formatChange);
      return { items, next: items.at(-1)?.revision ?? after };
    });
  }

  async store(
    session: SessionPrincipal,
    record: RecordKey,
    requestId: string,
    base: number,
    data: Uint8Array<ArrayBuffer>,
    resolvesId?: string,
  ) {
    this.objects.requireEnabled();
    const digest = createHash("sha256").update(data).digest("hex");
    const version = await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      await this.requireSync(tx.orm, session);
      const current = await this.head(tx.orm, session.accountId, record);
      if (current?.state === "deleted") throw new ApiError("CONFLICT");
      const existing = await tx.orm.public.HostedVersion.where({
        accountId: session.accountId,
        requestId,
      }).first();
      const writingUntil = new Date(this.clock().getTime() + writeLease);
      if (existing) {
        if (
          existing.digest !== digest ||
          existing.kind !== record.kind ||
          existing.recordId !== record.id ||
          existing.baseRevision !== base ||
          (existing.resolvesId ?? undefined) !== resolvesId ||
          existing.state === "discarded"
        ) {
          throw new ApiError("CONFLICT");
        }
        if (existing.revision !== null) return existing;
        if (existing.writingUntil && existing.writingUntil > this.clock())
          throw new ApiError("CONFLICT");
        const required4 = await tx.orm.public.HostedVersion.where({ id: existing.id }).updateFirst({
          writingUntil,
        });
        if (required4 === null) throw new Error("Record not found");
        return required4;
      }
      if (resolvesId) {
        await this.requireConflict(tx, session.accountId, record, resolvesId, base, current);
      }
      const { total } = await tx.orm.public.HostedVersion.where((v) =>
        and(v.accountId.eq(session.accountId), v.digest.isNotNull(), v.objectPurgedAt.isNull()),
      ).aggregate((a) => ({ total: a.count() }));
      if (total >= 128) {
        throw new ApiError("RATE_LIMITED");
      }
      return tx.orm.public.HostedVersion.create({
        accountId: session.accountId,
        recordId: record.id,
        kind: record.kind,
        requestId,
        digest,
        baseRevision: base,
        state: "pending",
        resolvesId,
        writingUntil,
      });
    });
    if (version.revision !== null) return formatChange(version);
    if (!version.writingUntil) throw new ApiError("CONFLICT");
    await this.objects.put(objectKey(version), data, version.writingUntil);
    const result = await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      const pending = await tx.orm.public.HostedVersion.where({ id: version.id }).firstOrThrow();
      if (pending.revision !== null) return pending;
      if (
        pending.state !== "pending" ||
        pending.writingUntil?.getTime() !== version.writingUntil?.getTime()
      ) {
        throw new ApiError("CONFLICT");
      }
      const current = await this.head(tx.orm, session.accountId, record);
      if (current?.state === "deleted") {
        const discarded = await tx.orm.public.HostedVersion.where({ id: version.id }).updateFirst({
          state: "discarded",
          writingUntil: null,
        });
        if (discarded === null) throw new Error("Record not found");
        return null;
      }
      if (resolvesId && base !== (current?.revision ?? 0)) {
        const discarded = await tx.orm.public.HostedVersion.where({ id: version.id }).updateFirst({
          state: "discarded",
          writingUntil: null,
        });
        if (discarded === null) throw new Error("Record not found");
        return null;
      }
      const revision = await this.advance(tx, session.accountId);
      const required3 = await tx.orm.public.HostedVersion.where({ id: version.id }).updateFirst({
        revision,
        state: base === (current?.revision ?? 0) ? "current" : "conflict",
        writingUntil: null,
      });
      if (required3 === null) throw new Error("Record not found");
      return required3;
    });
    if (!result) {
      await this.purgeObject(version);
      throw new ApiError("CONFLICT");
    }
    return formatChange(result);
  }

  async tombstone(session: SessionPrincipal, record: RecordKey) {
    this.objects.requireEnabled();
    await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      await this.requireSync(tx.orm, session);
      const current = await this.head(tx.orm, session.accountId, record);
      if (current?.state === "deleted") return;
      const revision = await this.advance(tx, session.accountId);
      await tx.orm.public.HostedVersion.create({
        accountId: session.accountId,
        recordId: record.id,
        kind: record.kind,
        requestId: crypto.randomUUID(),
        baseRevision: current?.revision ?? 0,
        revision,
        state: "deleted",
      });
    });
    const versions = await this.db.orm.public.HostedVersion.where({
      accountId: session.accountId,
      recordId: record.id,
      kind: record.kind,
    })
      .where((v) => and(v.digest.isNotNull(), v.objectPurgedAt.isNull()))
      .select("id", "accountId", "writingUntil")
      .all();
    if (versions.some((version) => version.writingUntil && version.writingUntil > this.clock())) {
      throw new ApiError("UNAVAILABLE");
    }
    try {
      for (const version of versions) await this.purgeObject(version);
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
  }

  async read(session: SessionPrincipal, id: string) {
    await this.requireSync(this.db.orm, session);
    const version = await this.db.orm.public.HostedVersion.where({
      id,
      accountId: session.accountId,
      objectPurgedAt: null,
    })
      .where((v) => v.state.in(["current", "conflict"]))
      .first();
    if (!version) throw new ApiError("NOT_FOUND");
    const record = { id: version.recordId, kind: version.kind };
    if ((await this.head(this.db.orm, session.accountId, record))?.state === "deleted")
      throw new ApiError("NOT_FOUND");
    const data = await this.objects.read(objectKey(version));
    if (createHash("sha256").update(data).digest("hex") !== version.digest) {
      throw new ApiError("UNAVAILABLE");
    }
    await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      if ((await this.head(tx.orm, session.accountId, record))?.state === "deleted")
        throw new ApiError("NOT_FOUND");
    });
    return data;
  }

  async purge(accountId: string, signal: AbortSignal) {
    if (await this.db.orm.public.HostedSync.where({ accountId }).first()) {
      this.objects.requireEnabled();
    }
    const files = await this.db.orm.public.HostedVersion.where({ accountId })
      .where((v) => v.digest.isNotNull())
      .orderBy((v) => v.id.asc())
      .all();
    if (files.some((file) => file.writingUntil && file.writingUntil > this.clock()))
      throw new Error("Transfers have not settled");
    await this.objects.purgeAccount(accountId, signal);
  }

  async purgeInactiveVersions() {
    if (!this.objects.enabled) return;
    const now = this.clock();
    // An abandoned lease can no longer be resumed after its storage reservation expires.
    const abandoned = await this.db.orm.public.HostedVersion.where({ state: "pending" })
      .where((v) => v.writingUntil.lte(new Date(now.getTime() - 60 * 60_000)))
      .select("id")
      .limit(32)
      .all();
    if (abandoned.length) {
      await this.db.orm.public.HostedVersion.where((v) =>
        v.id.in(abandoned.map((r) => r.id)),
      ).updateAndCount({ state: "discarded", writingUntil: null });
    }
    // A committed tombstone or discarded reservation is durable cleanup evidence.
    const rows = await this.db.client.query(
      this.db.client.raw.sql`
        SELECT v.id, v."accountId" FROM "public"."HostedVersion" v
        WHERE v.digest IS NOT NULL AND v."objectPurgedAt" IS NULL
          AND (v."writingUntil" IS NULL OR v."writingUntil" <= ${now.toISOString()})
          AND (v.state = 'discarded' OR EXISTS (
            SELECT 1 FROM "public"."HostedVersion" t
            WHERE t."accountId" = v."accountId" AND t.kind = v.kind AND t."recordId" = v."recordId"
              AND t.state = 'deleted'
          ))
        ORDER BY v.id LIMIT 32
      `
        .returnsRow({ id: "pg/uuid@1", accountId: "pg/uuid@1" })
        .build(),
    );
    for (const row of rows) await this.purgeObject(row);
  }

  private async purgeObject(version: Pick<HostedVersion, "id" | "accountId">) {
    await this.objects.delete(objectKey(version));
    await this.db.orm.public.HostedVersion.where({
      id: version.id,
      objectPurgedAt: null,
    }).updateAndCount({ objectPurgedAt: this.clock() });
  }

  private async requireConflict(
    tx: PostgresTransactionContext<Contract>,
    accountId: string,
    record: RecordKey,
    resolvesId: string,
    base: number,
    current: HostedVersion | null,
  ) {
    if (base !== (current?.revision ?? 0)) throw new ApiError("CONFLICT");
    const conflict = await tx.orm.public.HostedVersion.where({
      id: resolvesId,
      accountId,
      recordId: record.id,
      kind: record.kind,
      state: "conflict",
    })
      .select("id")
      .first();
    if (!conflict) throw new ApiError("NOT_FOUND");
    const prior = await tx.orm.public.HostedVersion.where({ accountId, resolvesId }).first();
    if (!prior) return;
    if (prior.state !== "discarded") throw new ApiError("CONFLICT");
    {
      const required2 = await tx.orm.public.HostedVersion.where({ id: prior.id }).updateFirst({
        resolvesId: null,
      });
      if (required2 === null) throw new Error("Record not found");
    }
  }

  private async requireSync(orm: PostgresClient<Contract>["orm"], session: SessionPrincipal) {
    this.objects.requireEnabled();
    if (!(await orm.public.HostedSync.where({ accountId: session.accountId }).first()))
      throw new ApiError("NOT_FOUND");
    await requireCurrentSession(orm, session, this.clock());
  }

  private async advance(tx: PostgresTransactionContext<Contract>, accountId: string) {
    const updated = await tx.orm.public.HostedSync.where({ accountId }).updateFirst(
      (s, { fns }) => ({
        revision: fns.raw`${s.revision} + 1`.returns("pg/int4@1"),
      }),
    );
    if (updated === null) throw new Error("Record not found");
    return updated.revision;
  }

  private head(
    orm: PostgresClient<Contract>["orm"],
    accountId: string,
    record: { id: string; kind: string },
  ) {
    return orm.public.HostedVersion.where({ accountId, recordId: record.id, kind: record.kind })
      .where((v) => v.state.in(["current", "deleted"]))
      .orderBy((v) => v.revision.desc())
      .first();
  }

  private async lockAccount(tx: PostgresTransactionContext<Contract>, session: SessionPrincipal) {
    await requireCurrentSession(tx.orm, session, this.clock());
    const locked = await tx.orm.public.AppAccount.where((a) =>
      and(a.id.eq(session.accountId), a.deletionConfirmedAt.isNull()),
    )
      .forUpdate()
      .select("id")
      .first();
    if (!locked) throw new ApiError("UNAUTHORIZED");
  }
}
