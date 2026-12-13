ALTER TYPE "StaffPermission" ADD VALUE 'assign_support_case';
ALTER TYPE "StaffPermission" ADD VALUE 'read_support_queue';
ALTER TYPE "StaffAuditPurpose" ADD VALUE 'handle_assigned_queue';
ALTER TYPE "StaffAuditPurpose" ADD VALUE 'claim_support_case';
ALTER TYPE "StaffReadOutcome" ADD VALUE 'assigned';
ALTER TABLE "DeletionSupportRequest" ADD COLUMN "assignedStaffId" UUID;
CREATE INDEX "DeletionSupportRequest_assignedStaffId_reference_idx" ON "DeletionSupportRequest"("assignedStaffId", "reference");
