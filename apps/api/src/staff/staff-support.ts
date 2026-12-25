import { Inject, Injectable } from "@nestjs/common";
import { and, or } from "@prisma/orm-postgres/orm-client";
import type { db } from "../prisma/db.js";
type StaffPermission = typeof db.nativeEnums.public.StaffPermission.Value;
import type { PostgresTransactionContext } from "@prisma/orm-postgres/runtime";
import type { Contract } from "../prisma/contract.d.js";
import type {
  StaffSupportCase,
  StaffSupportDecision,
  StaffSupportLookup,
  StaffSupportQueueQuery,
} from "@tallylane/contracts";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import { supportCaseDates, visibleSupportCases } from "../support/deletion-support-requests.js";
import {
  requireStaffPermission,
  requireStaffSession,
  type StaffPrincipal,
} from "./staff-sessions.js";

@Injectable()
export class StaffSupport {
  constructor(
    private readonly database: Database,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async lookup(staff: StaffPrincipal, input: StaffSupportLookup): Promise<StaffSupportCase> {
    try {
      return await retrySerializableTransaction(this.database, async (tx) => {
        const now = this.clock();
        await requireStaffSession(tx.orm, staff, now);
        await requireStaffPermission(tx.orm, staff.staffId, "read_support_case");
        const request = await tx.orm.public.DeletionSupportRequest.where({
          reference: input.reference,
        })
          .where(visibleSupportCases(now))
          .select("id", "provider", "status", "openedAt", "expiresAt", "closedAt")
          .first();
        if (!request) throw new ApiError("NOT_FOUND");
        // Keep the fence and every authorization row stable through the audit commit.
        await this.lockLookupRows(tx, staff, request.id, "read_support_case");
        await tx.orm.public.StaffReadAudit.create({
          staffId: staff.staffId,
          caseId: request.id,
          action: "read_support_case",
          purpose: input.purpose,
          outcome: "disclosed",
          occurredAt: now,
        });
        return { provider: request.provider, ...supportCaseDates(request, now) };
      });
    } catch (error) {
      if (error instanceof ApiError) throw error;
      console.error(JSON.stringify({ event: "staff_support_lookup_unavailable" }));
      throw new ApiError("UNAVAILABLE");
    }
  }

  private async lockLookupRows(
    tx: PostgresTransactionContext<Contract>,
    staff: StaffPrincipal,
    caseId: string,
    permission: StaffPermission,
  ) {
    // Lock in a stable order on the single transaction connection.
    const lockedAccount = await tx.orm.public.DeletionSupportRequest.where({ id: caseId })
      .select("accountId")
      .first();
    if (!lockedAccount) throw new ApiError("UNAVAILABLE");
    const a = await tx.orm.public.AppAccount.where({ id: lockedAccount.accountId })
      .forShare()
      .select("id")
      .first();
    const c = await tx.orm.public.DeletionSupportRequest.where({ id: caseId })
      .forShare()
      .select("id")
      .first();
    const s = await tx.orm.public.StaffSession.where({ id: staff.id })
      .forShare()
      .select("id")
      .first();
    const i = await tx.orm.public.StaffIdentity.where({ id: staff.staffId })
      .forShare()
      .select("id")
      .first();
    const g = await tx.orm.public.StaffPermissionGrant.where({ staffId: staff.staffId, permission })
      .forShare()
      .select("staffId")
      .first();
    if (!a || !c || !s || !i || !g) throw new ApiError("UNAVAILABLE");
  }

  async assign(staff: StaffPrincipal, reference: string) {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.lockStaffGrant(tx, staff, "assign_support_case", now);
      const request = await tx.orm.public.DeletionSupportRequest.where({
        reference,
        status: "open",
      })
        .where((r) =>
          and(
            r.expiresAt.gt(now),
            r.account.some((a) => a.deletionConfirmedAt.isNull()),
          ),
        )
        .select("id", "accountId", "assignedStaffId")
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      await this.lockCaseAccounts(tx, [request.accountId]);
      if (request.assignedStaffId === staff.staffId) return;
      if (request.assignedStaffId) throw new ApiError("CONFLICT");
      {
        const required2 = await tx.orm.public.DeletionSupportRequest.where({
          id: request.id,
          assignedStaffId: null,
          status: "open",
        }).updateFirst({ assignedStaffId: staff.staffId });
        if (required2 === null) throw new Error("Record not found");
      }
      await tx.orm.public.StaffReadAudit.create({
        staffId: staff.staffId,
        caseId: request.id,
        action: "assign_support_case",
        purpose: "claim_support_case",
        outcome: "assigned",
        occurredAt: now,
      });
    });
  }

  async accountSummary(staff: StaffPrincipal, reference: string) {
    try {
      return await retrySerializableTransaction(this.database, async (tx) => {
        const now = this.clock();
        await this.lockStaffGrant(tx, staff, "read_support_queue", now);
        const request = await tx.orm.public.DeletionSupportRequest.where({
          reference,
          assignedStaffId: staff.staffId,
        })
          .where(visibleSupportCases(now))
          .select("id", "accountId")
          .first();
        if (!request) throw new ApiError("NOT_FOUND");
        await this.lockCaseAccounts(tx, [request.accountId]);
        const methods = await tx.orm.public.SignInIdentity.where({ accountId: request.accountId })
          .orderBy((i, { fns }) =>
            fns.raw`CASE WHEN ${i.original} THEN 0 ELSE 1 END`.returns("pg/int4@1").asc(),
          )
          .select("provider", "original")
          .all();
        await tx.orm.public.StaffReadAudit.create({
          staffId: staff.staffId,
          caseId: request.id,
          action: "read_support_queue",
          purpose: "handle_assigned_queue",
          outcome: "disclosed",
          occurredAt: now,
        });
        return { reference, state: "active" as const, methods };
      });
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError("UNAVAILABLE");
    }
  }

  async queue(staff: StaffPrincipal, query: StaffSupportQueueQuery) {
    try {
      return await retrySerializableTransaction(this.database, async (tx) => {
        const now = this.clock();
        await this.lockStaffGrant(tx, staff, "read_support_queue", now);
        const cases = await tx.orm.public.DeletionSupportRequest.where({
          assignedStaffId: staff.staffId,
        })
          .where((r) =>
            and(
              visibleSupportCases(now)(r),
              ...(query.cursor ? [r.reference.gt(query.cursor)] : []),
              query.status === "open"
                ? and(r.status.eq("open"), r.expiresAt.gt(now))
                : or(r.status.neq("open"), r.expiresAt.lte(now)),
            ),
          )
          .orderBy((r) => r.reference.asc())
          .limit(26)
          .select("id", "accountId", "reference", "status", "openedAt", "closedAt", "expiresAt")
          .all();
        const page = cases.slice(0, 25);
        if (page.length) {
          await this.lockCaseAccounts(
            tx,
            page.map(({ accountId }) => accountId),
          );
          await tx.orm.public.StaffReadAudit.createAll(
            page.map(({ id }) => ({
              staffId: staff.staffId,
              caseId: id,
              action: "read_support_queue" as const,
              purpose: "handle_assigned_queue" as const,
              outcome: "disclosed" as const,
              occurredAt: now,
            })),
          );
        }
        return {
          items: page.map((record) => ({
            reference: record.reference,
            ...supportCaseDates(record, now),
          })),
          next: cases.length > 25 ? (page.at(-1)?.reference ?? null) : null,
        };
      });
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError("UNAVAILABLE");
    }
  }

  private async lockCaseAccounts(tx: PostgresTransactionContext<Contract>, accountIds: string[]) {
    const ids = [...new Set(accountIds)];
    const locked = await tx.orm.public.AppAccount.where((a) =>
      and(a.id.in(ids), a.deletionConfirmedAt.isNull()),
    )
      .orderBy((a) => a.id.asc())
      .forShare()
      .select("id")
      .all();
    if (locked.length !== ids.length) throw new ApiError("NOT_FOUND");
  }

  private async lockStaffGrant(
    tx: PostgresTransactionContext<Contract>,
    staff: StaffPrincipal,
    permission: StaffPermission,
    now: Date,
  ) {
    await requireStaffSession(tx.orm, staff, now);
    await requireStaffPermission(tx.orm, staff.staffId, permission);
    const s = await tx.orm.public.StaffSession.where({ id: staff.id })
      .forShare()
      .select("id")
      .first();
    const i = await tx.orm.public.StaffIdentity.where({ id: staff.staffId })
      .forShare()
      .select("id")
      .first();
    const g = await tx.orm.public.StaffPermissionGrant.where({ staffId: staff.staffId, permission })
      .forShare()
      .select("staffId")
      .first();
    if (!s || !i || !g) throw new ApiError("FORBIDDEN");
  }

  async decide(staff: StaffPrincipal, input: StaffSupportDecision) {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireStaffSession(tx.orm, staff, now);
      await requireStaffPermission(tx.orm, staff.staffId, "verify_support_case");
      const request = await tx.orm.public.DeletionSupportRequest.where({
        reference: input.reference,
        assignedStaffId: staff.staffId,
        status: "open",
        verificationExpiresAt: null,
      })
        .where((r) =>
          and(
            r.expiresAt.gt(now),
            r.originalUnavailableDeclaredAt.isNotNull(),
            r.account.some((a) => a.deletionConfirmedAt.isNull()),
          ),
        )
        .select("id", "accountId", "bindingId", "expiresAt", "verificationExpiresAt")
        .first();
      if (!request) throw new ApiError("NOT_FOUND");
      if (request.verificationExpiresAt) throw new ApiError("CONFLICT");
      await this.lockLookupRows(tx, staff, request.id, "verify_support_case");
      const binding = await tx.orm.public.SignInIdentity.where({
        id: request.bindingId,
        original: false,
      })
        .forShare()
        .select("id")
        .first();
      if (!binding) throw new ApiError("NOT_FOUND");
      {
        const required1 = await tx.orm.public.DeletionSupportRequest.where({
          id: request.id,
          status: "open",
        }).updateFirst(
          input.decision === "verify"
            ? {
                verificationExpiresAt: new Date(
                  Math.min(now.getTime() + 86_400_000, request.expiresAt.getTime()),
                ),
              }
            : { status: "denied", closedAt: now },
        );
        if (required1 === null) throw new Error("Record not found");
      }
      await tx.orm.public.StaffReadAudit.create({
        staffId: staff.staffId,
        caseId: request.id,
        action: "verify_support_case",
        purpose: input.reason,
        outcome: input.decision === "verify" ? "verified" : "denied",
        occurredAt: now,
      });
    });
  }
}
