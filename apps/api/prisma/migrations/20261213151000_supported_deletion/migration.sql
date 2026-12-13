ALTER TYPE "ProtectedIntent" ADD VALUE 'support_deletion_confirm';
ALTER TYPE "SupportRequestStatus" ADD VALUE 'denied';
ALTER TYPE "StaffPermission" ADD VALUE 'verify_support_case';
ALTER TYPE "StaffAuditPurpose" ADD VALUE 'eligible_secondary_proof';
ALTER TYPE "StaffAuditPurpose" ADD VALUE 'verification_not_satisfied';
ALTER TYPE "StaffReadOutcome" ADD VALUE 'verified';
ALTER TYPE "StaffReadOutcome" ADD VALUE 'denied';
ALTER TABLE "DeletionRequest" ADD COLUMN "supportCaseId" UUID;
ALTER TABLE "DeletionSupportRequest" ADD COLUMN "verificationExpiresAt" TIMESTAMPTZ(3);
