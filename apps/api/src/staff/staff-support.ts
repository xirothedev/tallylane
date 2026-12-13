import { Inject, Injectable } from "@nestjs/common";
import type { Prisma, StaffPermission } from "../generated/prisma/client.js";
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
        await requireStaffSession(tx, staff, now);
        await requireStaffPermission(tx, staff.staffId, "read_support_case");
        const request = await tx.deletionSupportRequest.findFirst({
          where: { reference: input.reference, ...visibleSupportCases(now) },
          select: {
            id: true,
            provider: true,
            status: true,
            openedAt: true,
            expiresAt: true,
            closedAt: true,
          },
        });
        if (!request) throw new ApiError("NOT_FOUND");
        // Keep the fence and every authorization row stable through the audit commit.
        const locked = await tx.$queryRaw<{ id: string }[]>`
          SELECT c.id FROM ${this.database.table("DeletionSupportRequest")} c
          JOIN ${this.database.table("AppAccount")} a ON a.id = c."accountId"
          CROSS JOIN ${this.database.table("StaffSession")} s
          JOIN ${this.database.table("StaffIdentity")} i ON i.id = s."staffId"
          JOIN ${this.database.table("StaffPermissionGrant")} g ON g."staffId" = i.id
          WHERE c.id = ${request.id}::uuid AND s.id = ${staff.id}::uuid
            AND g.permission = 'read_support_case'
          FOR SHARE OF a, c, i, s, g
        `;
        if (!locked.length) throw new ApiError("UNAVAILABLE");
        await tx.staffReadAudit.create({
          data: {
            staffId: staff.staffId,
            caseId: request.id,
            action: "read_support_case",
            purpose: input.purpose,
            outcome: "disclosed",
            occurredAt: now,
          },
        });
        return { provider: request.provider, ...supportCaseDates(request, now) };
      });
    } catch (error) {
      if (error instanceof ApiError) throw error;
      console.error(JSON.stringify({ event: "staff_support_lookup_unavailable" }));
      throw new ApiError("UNAVAILABLE");
    }
  }
  async assign(staff: StaffPrincipal, reference: string) {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await this.lockStaffGrant(tx, staff, "assign_support_case", now);
      const request = await tx.deletionSupportRequest.findFirst({
        where: {
          reference,
          status: "open",
          expiresAt: { gt: now },
          account: { deletionConfirmedAt: null },
        },
        select: { id: true, accountId: true, assignedStaffId: true },
      });
      if (!request) throw new ApiError("NOT_FOUND");
      await this.lockCaseAccounts(tx, [request.accountId]);
      if (request.assignedStaffId === staff.staffId) return;
      if (request.assignedStaffId) throw new ApiError("CONFLICT");
      await tx.deletionSupportRequest.update({
        where: { id: request.id, assignedStaffId: null, status: "open" },
        data: { assignedStaffId: staff.staffId },
      });
      await tx.staffReadAudit.create({
        data: {
          staffId: staff.staffId,
          caseId: request.id,
          action: "assign_support_case",
          purpose: "claim_support_case",
          outcome: "assigned",
          occurredAt: now,
        },
      });
    });
  }

  async accountSummary(staff: StaffPrincipal, reference: string) {
    try {
      return await retrySerializableTransaction(this.database, async (tx) => {
        const now = this.clock();
        await this.lockStaffGrant(tx, staff, "read_support_queue", now);
        const request = await tx.deletionSupportRequest.findFirst({
          where: { reference, assignedStaffId: staff.staffId, ...visibleSupportCases(now) },
          select: { id: true, accountId: true },
        });
        if (!request) throw new ApiError("NOT_FOUND");
        await this.lockCaseAccounts(tx, [request.accountId]);
        const methods = await tx.signInIdentity.findMany({
          where: { accountId: request.accountId },
          orderBy: { original: "desc" },
          select: { provider: true, original: true },
        });
        await tx.staffReadAudit.create({
          data: {
            staffId: staff.staffId,
            caseId: request.id,
            action: "read_support_queue",
            purpose: "handle_assigned_queue",
            outcome: "disclosed",
            occurredAt: now,
          },
        });
        return { reference, state: "active", methods };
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
        const cases = await tx.deletionSupportRequest.findMany({
          where: {
            ...visibleSupportCases(now),
            assignedStaffId: staff.staffId,
            ...(query.cursor && { reference: { gt: query.cursor } }),
            ...(query.status === "open"
              ? { status: "open", expiresAt: { gt: now } }
              : { AND: [{ OR: [{ status: { not: "open" } }, { expiresAt: { lte: now } }] }] }),
          },
          orderBy: { reference: "asc" },
          take: 26,
          select: {
            id: true,
            accountId: true,
            reference: true,
            status: true,
            openedAt: true,
            closedAt: true,
            expiresAt: true,
          },
        });
        const page = cases.slice(0, 25);
        if (page.length) {
          await this.lockCaseAccounts(
            tx,
            page.map(({ accountId }) => accountId),
          );
          await tx.staffReadAudit.createMany({
            data: page.map(({ id }) => ({
              staffId: staff.staffId,
              caseId: id,
              action: "read_support_queue",
              purpose: "handle_assigned_queue",
              outcome: "disclosed",
              occurredAt: now,
            })),
          });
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

  private async lockCaseAccounts(tx: Prisma.TransactionClient, accountIds: string[]) {
    const ids = [...new Set(accountIds)];
    const locked = await tx.$queryRaw<{ id: string }[]>`
      SELECT id FROM ${this.database.table("AppAccount")}
      WHERE id = ANY(${ids}::uuid[]) AND "deletionConfirmedAt" IS NULL
      ORDER BY id FOR SHARE
    `;
    if (locked.length !== ids.length) throw new ApiError("NOT_FOUND");
  }

  private async lockStaffGrant(
    tx: Prisma.TransactionClient,
    staff: StaffPrincipal,
    permission: StaffPermission,
    now: Date,
  ) {
    await requireStaffSession(tx, staff, now);
    await requireStaffPermission(tx, staff.staffId, permission);
    const locked = await tx.$queryRaw<{ id: string }[]>`
      SELECT s.id FROM ${this.database.table("StaffSession")} s
      JOIN ${this.database.table("StaffIdentity")} i ON i.id = s."staffId"
      JOIN ${this.database.table("StaffPermissionGrant")} g ON g."staffId" = i.id
      WHERE s.id = ${staff.id}::uuid AND g.permission::text = ${permission}
      FOR SHARE OF s, i, g
    `;
    if (!locked.length) throw new ApiError("FORBIDDEN");
  }

  async decide(staff: StaffPrincipal, input: StaffSupportDecision) {
    if (!this.config.SYNTHETIC_STAFF_PROOF_SECRET) throw new ApiError("UNAVAILABLE");
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      await requireStaffSession(tx, staff, now);
      await requireStaffPermission(tx, staff.staffId, "verify_support_case");
      const request = await tx.deletionSupportRequest.findFirst({
        where: {
          reference: input.reference,
          assignedStaffId: staff.staffId,
          status: "open",
          expiresAt: { gt: now },
          originalUnavailableDeclaredAt: { not: null },
          account: { deletionConfirmedAt: null },
        },
        select: {
          id: true,
          accountId: true,
          bindingId: true,
          expiresAt: true,
          verificationExpiresAt: true,
        },
      });
      if (!request) throw new ApiError("NOT_FOUND");
      if (request.verificationExpiresAt) throw new ApiError("CONFLICT");
      const locked = await tx.$queryRaw<{ id: string }[]>`
        SELECT a.id FROM ${this.database.table("AppAccount")} a
        JOIN ${this.database.table("SignInIdentity")} b ON b."accountId" = a.id
        CROSS JOIN ${this.database.table("StaffSession")} s
        JOIN ${this.database.table("StaffIdentity")} i ON i.id = s."staffId"
        JOIN ${this.database.table("StaffPermissionGrant")} g ON g."staffId" = i.id
        WHERE a.id = ${request.accountId}::uuid AND a."deletionConfirmedAt" IS NULL
          AND b.id = ${request.bindingId}::uuid AND NOT b.original
          AND s.id = ${staff.id}::uuid AND g.permission = 'verify_support_case'
        FOR SHARE OF a, b, s, i, g
      `;
      if (!locked.length) throw new ApiError("NOT_FOUND");
      await tx.deletionSupportRequest.update({
        where: { id: request.id, status: "open" },
        data:
          input.decision === "verify"
            ? {
                verificationExpiresAt: new Date(
                  Math.min(now.getTime() + 86_400_000, request.expiresAt.getTime()),
                ),
              }
            : { status: "denied", closedAt: now },
      });
      await tx.staffReadAudit.create({
        data: {
          staffId: staff.staffId,
          caseId: request.id,
          action: "verify_support_case",
          purpose: input.reason,
          outcome: input.decision === "verify" ? "verified" : "denied",
          occurredAt: now,
        },
      });
    });
  }
}
