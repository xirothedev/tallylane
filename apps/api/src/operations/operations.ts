import { Inject, Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Models } from "../prisma/contract.d.js";
type RolloutRevision = Scalars<Models.public_RolloutRevision>;
import {
  auditEventsSchema,
  capabilitySchema,
  incidentSchema,
  type AuditQuery,
  type IncidentQuery,
  type RolloutChange,
} from "@tallylane/contracts";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash } from "../identity/credentials.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import {
  requireStaffPermission,
  requireStaffSession,
  type StaffPrincipal,
} from "../staff/staff-sessions.js";

@Injectable()
export class Operations {
  constructor(
    private readonly database: Database,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async serviceStatus() {
    let dependency: "ready" | "unavailable" = "ready";
    try {
      await this.database.client.query(
        this.database.client.raw.sql`SELECT 1 AS one`.returnsRow({ one: "pg/int4@1" }).build(),
      );
    } catch {
      dependency = "unavailable";
    }
    return {
      build: this.config.API_BUILD,
      environment: this.config.API_ENV,
      checkedAt: this.clock().toISOString(),
      dependency,
    };
  }

  async incidents(query: IncidentQuery) {
    const entries = await this.database.orm.public.OperationsIncident.where((i) =>
      and(
        ...(query.status ? [i.status.eq(query.status)] : []),
        ...(query.cursor ? [i.id.gt(query.cursor)] : []),
      ),
    )
      .orderBy((i) => i.id.asc())
      .limit(26)
      .all();
    const items = entries.slice(0, 25).map(this.incidentDto);
    return { items, next: entries.length > 25 ? (items.at(-1)?.id ?? null) : null };
  }

  async incident(id: string) {
    const item = await this.database.orm.public.OperationsIncident.where({ id }).first();
    if (!item) throw new ApiError("NOT_FOUND");
    return this.incidentDto(item);
  }

  async audit(staff: StaffPrincipal, query: AuditQuery) {
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireStaffSession(tx.orm, staff, now);
      await requireStaffPermission(
        tx.orm,
        staff.staffId,
        query.domain === "support" ? "read_support_audit" : "read_operations_audit",
      );
      const cutoff = new Date(now.getTime() - 30 * 86_400_000);
      const items =
        query.domain === "support"
          ? (
              await tx.orm.public.StaffReadAudit.where((a) =>
                and(a.occurredAt.gt(cutoff), ...(query.cursor ? [a.id.gt(query.cursor)] : [])),
              )
                .orderBy((a) => a.id.asc())
                .limit(26)
                .all()
            ).map((entry) => ({
              id: entry.id,
              actor: entry.staffId,
              action: entry.action,
              target: entry.caseId,
              reason: entry.purpose,
              outcome: entry.outcome,
              occurredAt: entry.occurredAt.toISOString(),
            }))
          : (
              await tx.orm.public.RolloutRevision.where((r) =>
                and(
                  r.changedAt.gt(cutoff),
                  r.staffId.isNotNull(),
                  ...(query.cursor ? [r.id.gt(query.cursor)] : []),
                ),
              )
                .orderBy((r) => r.id.asc())
                .limit(26)
                .all()
            ).map((entry) => ({
              id: entry.id,
              actor: entry.staffId!,
              action: "rollout_change" as const,
              target: entry.capability,
              reason: entry.reason,
              outcome: entry.enabled ? ("enabled" as const) : ("paused" as const),
              occurredAt: entry.changedAt.toISOString(),
            }));
      const page = items.slice(0, 25);
      return auditEventsSchema.parse({
        items: page,
        next: items.length > 25 ? (page.at(-1)?.id ?? null) : null,
      });
    });
  }

  async requireEnabled(capability: string) {
    if (this.config.local) return;
    const row = await this.database.orm.public.RolloutRevision.where({ capability })
      .orderBy((r) => r.revision.desc())
      .first();
    const enabled = row ? this.state(row, this.clock()).enabled : this.enabledByDefault(capability);
    if (!enabled) throw new ApiError("UNAVAILABLE");
  }

  // Applies until staff record a revision, which then decides, including when it expires.
  private enabledByDefault(capability: string) {
    if (capability === "hosted_sync") return !!this.config.SYNC_S3_ENDPOINT;
    return (
      capability === "google_sign_in" &&
      this.config.GOOGLE_SIGN_IN_ACCEPTED === "true" &&
      !!this.config.GOOGLE_CLIENT_ID
    );
  }

  async clientCapabilities() {
    return {
      rollout: await this.rollout(),
      cloudAutomation: { available: Boolean(this.config.llm) },
    };
  }

  async rollout() {
    const now = this.clock();
    return Promise.all(
      capabilitySchema.options.map(async (capability) => {
        const revision = await this.database.orm.public.RolloutRevision.where({ capability })
          .orderBy((r) => r.revision.desc())
          .first();
        return revision
          ? this.state(revision, now)
          : {
              capability,
              revision: 0,
              enabled: this.enabledByDefault(capability),
              expiresAt: null,
            };
      }),
    );
  }

  async change(staff: StaffPrincipal, input: RolloutChange) {
    const digest = await credentialHash(
      JSON.stringify([
        input.capability,
        input.revision,
        input.reason,
        input.command.action,
        input.command.action === "enable"
          ? input.command.minutes
          : input.command.action === "restore"
            ? input.command.revision
            : null,
      ]),
    );
    return retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireStaffSession(tx.orm, staff, now);
      await requireStaffPermission(tx.orm, staff.staffId, "change_rollout");
      const existing = await tx.orm.public.RolloutRevision.where({
        staffId: staff.staffId,
        requestKey: input.key,
      }).first();
      if (existing) {
        if (existing.requestDigest !== digest) throw new ApiError("CONFLICT");
        const latest = await tx.orm.public.RolloutRevision.where({
          capability: existing.capability,
        })
          .orderBy((r) => r.revision.desc())
          .firstOrThrow();
        return this.state(latest, now);
      }
      const current = await tx.orm.public.RolloutRevision.where({ capability: input.capability })
        .orderBy((r) => r.revision.desc())
        .first();
      if (input.revision !== (current?.revision ?? 0)) throw new ApiError("CONFLICT");
      let expiresAt: Date | null = null;
      if (input.command.action === "restore") {
        const prior = await tx.orm.public.RolloutRevision.where({
          capability: input.capability,
          revision: input.command.revision,
        }).first();
        if (!prior || prior.revision >= input.revision) throw new ApiError("NOT_FOUND");
        if (prior.expiresAt && prior.expiresAt > now) expiresAt = prior.expiresAt;
      } else if (input.command.action === "enable") {
        expiresAt = new Date(now.getTime() + input.command.minutes * 60_000);
      }
      if (expiresAt && !this.allowed(input.capability)) throw new ApiError("FORBIDDEN");
      const result = await tx.orm.public.RolloutRevision.create({
        capability: input.capability,
        revision: input.revision + 1,
        staffId: staff.staffId,
        requestKey: input.key,
        requestDigest: digest,
        reason: input.reason,
        changedAt: now,
        enabled: expiresAt !== null,
        expiresAt,
      });
      return this.state(result, now);
    });
  }

  private state(row: RolloutRevision, now: Date) {
    return {
      capability: capabilitySchema.parse(row.capability),
      revision: row.revision,
      enabled:
        row.enabled && !!row.expiresAt && row.expiresAt > now && this.allowed(row.capability),
      expiresAt: row.expiresAt?.toISOString() ?? null,
    };
  }

  private allowed(capability: string) {
    if (!this.config.ROLLOUT_ALLOWED.split(",").includes(capability)) return false;
    return capability === "google_sign_in"
      ? !!this.config.GOOGLE_CLIENT_ID
      : capability === "remote_diagnostics"
        ? !!this.config.DIAGNOSTICS_WORKER_URL
        : false;
  }

  private incidentDto(item: {
    id: string;
    status: string;
    dependency: string;
    openedAt: Date;
    updatedAt: Date;
  }) {
    return incidentSchema.parse({
      ...item,
      openedAt: item.openedAt.toISOString(),
      updatedAt: item.updatedAt.toISOString(),
    });
  }
}
