import { Inject, Injectable } from "@nestjs/common";
import type { HostedVersion, Prisma } from "../generated/prisma/client.js";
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
      const sync = await tx.hostedSync.upsert({
        where: { accountId: session.accountId },
        update: {},
        create: { accountId: session.accountId },
      });
      return { enabled: true, revision: sync.revision };
    });
  }

  async status(session: SessionPrincipal) {
    const sync = await this.db.hostedSync.findUnique({
      where: { accountId: session.accountId },
      select: { revision: true },
    });
    return { enabled: !!sync, revision: sync?.revision ?? 0 };
  }

  async feed(session: SessionPrincipal, after: number) {
    return retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      await this.requireSync(tx, session);
      const versions = await tx.hostedVersion.findMany({
        where: { accountId: session.accountId, revision: { gt: after } },
        orderBy: { revision: "asc" },
        take: 100,
      });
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
      await this.requireSync(tx, session);
      const current = await this.head(tx, session.accountId, record);
      if (current?.state === "deleted") throw new ApiError("CONFLICT");
      const existing = await tx.hostedVersion.findUnique({
        where: { accountId_requestId: { accountId: session.accountId, requestId } },
      });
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
        return tx.hostedVersion.update({ where: { id: existing.id }, data: { writingUntil } });
      }
      if (resolvesId) {
        await this.requireConflict(tx, session.accountId, record, resolvesId, base, current);
      }
      if (
        (await tx.hostedVersion.count({
          where: { accountId: session.accountId, digest: { not: null }, objectPurgedAt: null },
        })) >= 128
      ) {
        throw new ApiError("RATE_LIMITED");
      }
      return tx.hostedVersion.create({
        data: {
          accountId: session.accountId,
          recordId: record.id,
          kind: record.kind,
          requestId,
          digest,
          baseRevision: base,
          state: "pending",
          resolvesId,
          writingUntil,
        },
      });
    });
    if (version.revision !== null) return formatChange(version);
    if (!version.writingUntil) throw new ApiError("CONFLICT");
    await this.objects.put(objectKey(version), data, version.writingUntil);
    const result = await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      const pending = await tx.hostedVersion.findFirstOrThrow({ where: { id: version.id } });
      if (pending.revision !== null) return pending;
      if (
        pending.state !== "pending" ||
        pending.writingUntil?.getTime() !== version.writingUntil?.getTime()
      ) {
        throw new ApiError("CONFLICT");
      }
      const current = await this.head(tx, session.accountId, record);
      if (current?.state === "deleted") {
        await tx.hostedVersion.update({
          where: { id: version.id },
          data: { state: "discarded", writingUntil: null },
        });
        return null;
      }
      if (resolvesId && base !== (current?.revision ?? 0)) {
        await tx.hostedVersion.update({
          where: { id: version.id },
          data: { state: "discarded", writingUntil: null },
        });
        return null;
      }
      const revision = await this.advance(tx, session.accountId);
      return tx.hostedVersion.update({
        where: { id: version.id },
        data: {
          revision,
          state: base === (current?.revision ?? 0) ? "current" : "conflict",
          writingUntil: null,
        },
      });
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
      await this.requireSync(tx, session);
      const current = await this.head(tx, session.accountId, record);
      if (current?.state === "deleted") return;
      const revision = await this.advance(tx, session.accountId);
      await tx.hostedVersion.create({
        data: {
          accountId: session.accountId,
          recordId: record.id,
          kind: record.kind,
          requestId: crypto.randomUUID(),
          baseRevision: current?.revision ?? 0,
          revision,
          state: "deleted",
        },
      });
    });
    const versions = await this.db.hostedVersion.findMany({
      where: {
        accountId: session.accountId,
        recordId: record.id,
        kind: record.kind,
        digest: { not: null },
        objectPurgedAt: null,
      },
      select: { id: true, accountId: true, writingUntil: true },
    });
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
    await this.requireSync(this.db, session);
    const version = await this.db.hostedVersion.findFirst({
      where: {
        id,
        accountId: session.accountId,
        objectPurgedAt: null,
        state: { in: ["current", "conflict"] },
      },
    });
    if (!version) throw new ApiError("NOT_FOUND");
    const record = { id: version.recordId, kind: version.kind };
    if ((await this.head(this.db, session.accountId, record))?.state === "deleted")
      throw new ApiError("NOT_FOUND");
    const data = await this.objects.read(objectKey(version));
    if (createHash("sha256").update(data).digest("hex") !== version.digest) {
      throw new ApiError("UNAVAILABLE");
    }
    await retrySerializableTransaction(this.db, async (tx) => {
      await this.lockAccount(tx, session);
      if ((await this.head(tx, session.accountId, record))?.state === "deleted")
        throw new ApiError("NOT_FOUND");
    });
    return data;
  }

  async purge(accountId: string, signal: AbortSignal) {
    if (await this.db.hostedSync.findUnique({ where: { accountId } })) {
      this.objects.requireEnabled();
    }
    const files = await this.db.hostedVersion.findMany({
      where: { accountId, digest: { not: null } },
      orderBy: { id: "asc" },
    });
    if (files.some((file) => file.writingUntil && file.writingUntil > this.clock()))
      throw new Error("Transfers have not settled");
    await this.objects.purgeAccount(accountId, signal);
  }

  async purgeInactiveVersions() {
    if (!this.objects.enabled) return;
    const now = this.clock();
    // An abandoned lease can no longer be resumed after its storage reservation expires.
    await this.db.hostedVersion.updateMany({
      where: { state: "pending", writingUntil: { lte: new Date(now.getTime() - 60 * 60_000) } },
      data: { state: "discarded", writingUntil: null },
      limit: 32,
    });
    // A committed tombstone or discarded reservation is durable cleanup evidence.
    const rows = await this.db.$queryRaw<{ id: string; accountId: string }[]>`
      SELECT v.id, v."accountId" FROM ${this.db.table("HostedVersion")} v
      WHERE v.digest IS NOT NULL AND v."objectPurgedAt" IS NULL
        AND (v."writingUntil" IS NULL OR v."writingUntil" <= ${now})
        AND (v.state = 'discarded' OR EXISTS (
          SELECT 1 FROM ${this.db.table("HostedVersion")} t
          WHERE t."accountId" = v."accountId" AND t.kind = v.kind AND t."recordId" = v."recordId"
            AND t.state = 'deleted'
        ))
      ORDER BY v.id LIMIT 32
    `;
    for (const row of rows) await this.purgeObject(row);
  }

  private async purgeObject(version: Pick<HostedVersion, "id" | "accountId">) {
    await this.objects.delete(objectKey(version));
    await this.db.hostedVersion.updateMany({
      where: { id: version.id, objectPurgedAt: null },
      data: { objectPurgedAt: this.clock() },
    });
  }

  private async requireConflict(
    tx: Prisma.TransactionClient,
    accountId: string,
    record: RecordKey,
    resolvesId: string,
    base: number,
    current: HostedVersion | null,
  ) {
    if (base !== (current?.revision ?? 0)) throw new ApiError("CONFLICT");
    const conflict = await tx.hostedVersion.findFirst({
      where: {
        id: resolvesId,
        accountId,
        recordId: record.id,
        kind: record.kind,
        state: "conflict",
      },
      select: { id: true },
    });
    if (!conflict) throw new ApiError("NOT_FOUND");
    const prior = await tx.hostedVersion.findUnique({
      where: { accountId_resolvesId: { accountId, resolvesId } },
    });
    if (!prior) return;
    if (prior.state !== "discarded") throw new ApiError("CONFLICT");
    await tx.hostedVersion.update({ where: { id: prior.id }, data: { resolvesId: null } });
  }

  private async requireSync(tx: Prisma.TransactionClient, session: SessionPrincipal) {
    this.objects.requireEnabled();
    if (!(await tx.hostedSync.findUnique({ where: { accountId: session.accountId } })))
      throw new ApiError("NOT_FOUND");
    await requireCurrentSession(tx, session, this.clock());
  }

  private async advance(tx: Prisma.TransactionClient, accountId: string) {
    const updated = await tx.hostedSync.update({
      where: { accountId },
      data: { revision: { increment: 1 } },
    });
    return updated.revision;
  }

  private head(
    tx: Prisma.TransactionClient,
    accountId: string,
    record: { id: string; kind: string },
  ) {
    return tx.hostedVersion.findFirst({
      where: {
        accountId,
        recordId: record.id,
        kind: record.kind,
        state: { in: ["current", "deleted"] },
      },
      orderBy: { revision: "desc" },
    });
  }

  private async lockAccount(tx: Prisma.TransactionClient, session: SessionPrincipal) {
    await requireCurrentSession(tx, session, this.clock());
    const locked = await tx.$queryRaw<{ id: string }[]>`
      SELECT id FROM ${this.db.table("AppAccount")}
      WHERE id = ${session.accountId}::uuid AND "deletionConfirmedAt" IS NULL FOR UPDATE
    `;
    if (!locked.length) throw new ApiError("UNAUTHORIZED");
  }
}
