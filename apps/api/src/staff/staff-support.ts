import { Inject, Injectable } from "@nestjs/common";
import type { StaffSupportCase, StaffSupportLookup } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import { supportCaseDates, visibleSupportCases } from "../support/deletion-support-requests.js";
import { requireStaffSession, type StaffPrincipal } from "./staff-sessions.js";

@Injectable()
export class StaffSupport {
  constructor(
    private readonly database: Database,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  async lookup(staff: StaffPrincipal, input: StaffSupportLookup): Promise<StaffSupportCase> {
    try {
      return await retrySerializableTransaction(this.database, async (tx) => {
        const now = this.clock();
        await requireStaffSession(tx, staff, now);
        const permission = await tx.staffPermissionGrant.findUnique({
          where: {
            staffId_permission: { staffId: staff.staffId, permission: "read_support_case" },
          },
          select: { staffId: true },
        });
        if (!permission) throw new ApiError("FORBIDDEN");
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
}
