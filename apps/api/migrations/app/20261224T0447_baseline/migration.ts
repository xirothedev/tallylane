#!/usr/bin/env -S node
import type { Contract as End } from "../../snapshots/1628f1924560d3743d2700ae460e0df325ed62d792fa807eb8ed0f20878c7e28/contract";
import endContract from "../../snapshots/1628f1924560d3743d2700ae460e0df325ed62d792fa807eb8ed0f20878c7e28/contract.json" with { type: "json" };
import {
  Migration,
  MigrationCLI,
  checkExpression,
  col,
  fn,
  lit,
  primaryKey,
  sql,
} from "@prisma/orm-postgres/migration";

export default class M extends Migration<never, End> {
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.createSchema({ schema: "public" }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "AuthIntent",
        members: ["sign_in", "register"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "DeletionStepKind",
        members: ["provider_access", "hosted_storage", "account_data"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "DeletionStepState",
        members: ["queued", "running", "completed", "failed"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "LinkStatus",
        members: ["pending", "confirmed", "canceled", "expired", "conflict"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "ProtectedIntent",
        members: [
          "link_candidate",
          "link_confirm",
          "unlink",
          "deletion_confirm",
          "support_deletion_open",
          "support_deletion_confirm",
        ],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "Provider",
        members: ["apple", "google"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "StaffAuditPurpose",
        members: [
          "handle_deletion_support",
          "eligible_secondary_proof",
          "verification_not_satisfied",
          "handle_assigned_queue",
          "claim_support_case",
        ],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "StaffPermission",
        members: [
          "read_support_case",
          "verify_support_case",
          "read_diagnostics",
          "assign_support_case",
          "read_support_queue",
          "read_operations",
          "read_support_audit",
          "read_operations_audit",
          "read_rollout",
          "change_rollout",
        ],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "StaffReadOutcome",
        members: ["disclosed", "verified", "denied", "assigned"],
      }),
      this.createNativeEnumType({
        schema: "public",
        typeName: "SupportRequestStatus",
        members: ["open", "canceled", "expired", "denied"],
      }),
      this.createTable({
        schema: "public",
        table: "AppAccount",
        columns: [
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("deletionConfirmedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "AppAccount_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "AppSession",
        columns: [
          col("accessExpiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("accessHash", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("identityId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("refreshExpiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("refreshHash", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("revokedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "AppSession_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "AuthChallenge",
        columns: [
          col("consumedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("intent", '"AuthIntent"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "AuthIntent" } },
          }),
          col("nonce", "character varying(64)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
          col("provider", '"Provider"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "Provider" } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "AuthChallenge_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "DeletionRecovery",
        columns: [
          col("digest", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
        ],
        constraints: [primaryKey(["digest"], { name: "DeletionRecovery_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "DeletionRequest",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("completedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("confirmedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("receiptHash", "character(64)", {
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("supportCaseId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "DeletionRequest_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "DeletionStep",
        columns: [
          col("attempts", "int4", {
            notNull: true,
            default: lit(0),
            codecRef: { codecId: "pg/int4@1" },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("kind", '"DeletionStepKind"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "DeletionStepKind" } },
          }),
          col("leaseToken", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("leaseUntil", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("nextAttemptAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("requestId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("state", '"DeletionStepState"', {
            notNull: true,
            default: lit("queued"),
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "DeletionStepState" } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "DeletionStep_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "DeletionSupportRequest",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("assignedStaffId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("bindingId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("closedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("openedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("originalUnavailableDeclaredAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("provider", '"Provider"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "Provider" } },
          }),
          col("reference", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("status", '"SupportRequestStatus"', {
            notNull: true,
            default: lit("open"),
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "SupportRequestStatus" } },
          }),
          col("verificationExpiresAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "DeletionSupportRequest_pkey" }),
          checkExpression(
            "DeletionSupportRequest_closure",
            sql`((status = 'open'::"SupportRequestStatus") = ("closedAt" IS NULL))`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "HostedSync",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("revision", "int4", {
            notNull: true,
            default: lit(0),
            codecRef: { codecId: "pg/int4@1" },
          }),
        ],
        constraints: [
          primaryKey(["accountId"], { name: "HostedSync_pkey" }),
          checkExpression("HostedSync_revision_check", sql`(revision >= 0)`),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "HostedVersion",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("baseRevision", "int4", { notNull: true, codecRef: { codecId: "pg/int4@1" } }),
          col("digest", "character(64)", {
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("kind", "character varying(24)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 24 } },
          }),
          col("objectPurgedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("recordId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("requestId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("resolvesId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("revision", "int4", { codecRef: { codecId: "pg/int4@1" } }),
          col("state", "character varying(12)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 12 } },
          }),
          col("writingUntil", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "HostedVersion_pkey" }),
          checkExpression(
            "HostedVersion_check",
            sql`(((state)::text = ANY ((ARRAY['pending'::character varying, 'discarded'::character varying])::text[])) = (revision IS NULL))`,
          ),
          checkExpression(
            "HostedVersion_kind_check",
            sql`((kind)::text = ANY ((ARRAY['transactions'::character varying, 'spending_accounts'::character varying])::text[]))`,
          ),
          checkExpression(
            "HostedVersion_state_check",
            sql`((state)::text = ANY ((ARRAY['pending'::character varying, 'current'::character varying, 'conflict'::character varying, 'deleted'::character varying, 'discarded'::character varying])::text[]))`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "IdentityDeletionGuard",
        columns: [
          col("candidateKey", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("releasedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("requestId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["candidateKey"], { name: "IdentityDeletionGuard_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "OperationsIncident",
        columns: [
          col("dependency", "character varying(20)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 20 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("openedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("status", "character varying(20)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 20 } },
          }),
          col("updatedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
        ],
        constraints: [
          primaryKey(["id"], { name: "OperationsIncident_pkey" }),
          checkExpression(
            "OperationsIncident_valid",
            sql`(((status)::text = ANY ((ARRAY['investigating'::character varying, 'monitoring'::character varying, 'resolved'::character varying])::text[])) AND ((dependency)::text = ANY ((ARRAY['api'::character varying, 'database'::character varying, 'identity'::character varying, 'diagnostics'::character varying, 'sync'::character varying])::text[])))`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "PendingSignInLink",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("candidateKey", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("issuer", "character varying(255)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
          col("provider", '"Provider"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "Provider" } },
          }),
          col("status", '"LinkStatus"', {
            notNull: true,
            default: lit("pending"),
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "LinkStatus" } },
          }),
          col("subject", "character varying(255)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "PendingSignInLink_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "ProtectedChallenge",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("consumedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("createdAt", "timestamptz(3)", {
            notNull: true,
            default: fn(sql`now()`),
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("intent", '"ProtectedIntent"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "ProtectedIntent" } },
          }),
          col("nonce", "character varying(64)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
          col("provider", '"Provider"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "Provider" } },
          }),
          col("targetId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "ProtectedChallenge_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "RolloutRevision",
        columns: [
          col("capability", "character varying(32)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("changedAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("enabled", "bool", { notNull: true, codecRef: { codecId: "pg/bool@1" } }),
          col("expiresAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("reason", "character varying(32)", {
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 32 } },
          }),
          col("requestDigest", "character(64)", {
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("requestKey", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
          col("revision", "int4", { notNull: true, codecRef: { codecId: "pg/int4@1" } }),
          col("staffId", "uuid", { codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [
          primaryKey(["capability", "revision"], { name: "RolloutRevision_pkey" }),
          checkExpression(
            "RolloutRevision_valid",
            sql`((revision > 0) AND (enabled = ("expiresAt" IS NOT NULL)) AND ((capability)::text = ANY ((ARRAY['google_sign_in'::character varying, 'remote_diagnostics'::character varying, 'hosted_sync'::character varying])::text[])) AND ((reason)::text = ANY ((ARRAY['release_validation'::character varying, 'incident_response'::character varying, 'restore_previous'::character varying])::text[])))`,
          ),
        ],
      }),
      this.createTable({
        schema: "public",
        table: "SignInIdentity",
        columns: [
          col("accountId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("issuer", "character varying(255)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
          col("original", "bool", { notNull: true, codecRef: { codecId: "pg/bool@1" } }),
          col("provider", '"Provider"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "Provider" } },
          }),
          col("subject", "character varying(255)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 255 } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "SignInIdentity_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "StaffChallenge",
        columns: [
          col("consumedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("nonce", "character varying(64)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 64 } },
          }),
        ],
        constraints: [primaryKey(["id"], { name: "StaffChallenge_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "StaffIdentity",
        columns: [
          col("disabledAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("handle", "character varying(128)", {
            notNull: true,
            codecRef: { codecId: "sql/varchar@1", typeParams: { length: 128 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "StaffIdentity_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "StaffPermissionGrant",
        columns: [
          col("permission", '"StaffPermission"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "StaffPermission" } },
          }),
          col("staffId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["staffId", "permission"], { name: "StaffPermissionGrant_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "StaffReadAudit",
        columns: [
          col("action", '"StaffPermission"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "StaffPermission" } },
          }),
          col("caseId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("occurredAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("outcome", '"StaffReadOutcome"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "StaffReadOutcome" } },
          }),
          col("purpose", '"StaffAuditPurpose"', {
            notNull: true,
            codecRef: { codecId: "pg/enum@1", typeParams: { typeName: "StaffAuditPurpose" } },
          }),
          col("staffId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "StaffReadAudit_pkey" })],
      }),
      this.createTable({
        schema: "public",
        table: "StaffSession",
        columns: [
          col("accessHash", "character(64)", {
            notNull: true,
            codecRef: { codecId: "sql/char@1", typeParams: { length: 64 } },
          }),
          col("expiresAt", "timestamptz(3)", {
            notNull: true,
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("id", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
          col("revokedAt", "timestamptz(3)", {
            codecRef: { codecId: "pg/timestamptz-date@1", typeParams: { precision: 3 } },
          }),
          col("staffId", "uuid", { notNull: true, codecRef: { codecId: "pg/uuid@1" } }),
        ],
        constraints: [primaryKey(["id"], { name: "StaffSession_pkey" })],
      }),
      this.createIndex({
        schema: "public",
        table: "AppSession",
        index: "AppSession_accessHash_key",
        columns: ["accessHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "AppSession",
        index: "AppSession_accountId_idx",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "AppSession",
        index: "AppSession_identityId_idx",
        columns: ["identityId"],
      }),
      this.createIndex({
        schema: "public",
        table: "AppSession",
        index: "AppSession_refreshExpiresAt_idx",
        columns: ["refreshExpiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "AppSession",
        index: "AppSession_refreshHash_key",
        columns: ["refreshHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "AuthChallenge",
        index: "AuthChallenge_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionRequest",
        index: "DeletionRequest_accountId_key",
        columns: ["accountId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionRequest",
        index: "DeletionRequest_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionRequest",
        index: "DeletionRequest_receiptHash_key",
        columns: ["receiptHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionStep",
        index: "DeletionStep_requestId_kind_key",
        columns: ["requestId", "kind"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionStep",
        index: "DeletionStep_state_nextAttemptAt_idx",
        columns: ["state", "nextAttemptAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_accountId_status_idx",
        columns: ["accountId", "status"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_assignedStaffId_reference_idx",
        columns: ["assignedStaffId", "reference"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_closedAt_idx",
        columns: ["closedAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_one_open",
        columns: ["accountId"],
        extras: { where: sql`(status = 'open'::"SupportRequestStatus")`, unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_reference_key",
        columns: ["reference"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "DeletionSupportRequest",
        index: "DeletionSupportRequest_status_expiresAt_idx",
        columns: ["status", "expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "HostedVersion",
        index: "HostedVersion_accountId_kind_recordId_revision_idx",
        columns: ["accountId", "kind", "recordId", "revision"],
      }),
      this.createIndex({
        schema: "public",
        table: "HostedVersion",
        index: "HostedVersion_accountId_requestId_key",
        columns: ["accountId", "requestId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "HostedVersion",
        index: "HostedVersion_accountId_resolvesId_key",
        columns: ["accountId", "resolvesId"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "HostedVersion",
        index: "HostedVersion_accountId_revision_key",
        columns: ["accountId", "revision"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "IdentityDeletionGuard",
        index: "IdentityDeletionGuard_requestId_idx",
        columns: ["requestId"],
      }),
      this.createIndex({
        schema: "public",
        table: "PendingSignInLink",
        index: "PendingSignInLink_accountId_provider_status_idx",
        columns: ["accountId", "provider", "status"],
      }),
      this.createIndex({
        schema: "public",
        table: "PendingSignInLink",
        index: "PendingSignInLink_candidateKey_status_idx",
        columns: ["candidateKey", "status"],
      }),
      this.createIndex({
        schema: "public",
        table: "PendingSignInLink",
        index: "PendingSignInLink_one_pending",
        columns: ["accountId", "provider"],
        extras: { where: sql`(status = 'pending'::"LinkStatus")`, unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "ProtectedChallenge",
        index: "ProtectedChallenge_accountId_idx",
        columns: ["accountId"],
      }),
      this.createIndex({
        schema: "public",
        table: "ProtectedChallenge",
        index: "ProtectedChallenge_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "RolloutRevision",
        index: "RolloutRevision_id_key",
        columns: ["id"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "RolloutRevision",
        index: "RolloutRevision_staffId_requestKey_key",
        columns: ["staffId", "requestKey"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "SignInIdentity",
        index: "SignInIdentity_accountId_provider_key",
        columns: ["accountId", "provider"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "SignInIdentity",
        index: "SignInIdentity_issuer_subject_key",
        columns: ["issuer", "subject"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "SignInIdentity",
        index: "SignInIdentity_one_original",
        columns: ["accountId"],
        extras: { where: sql`original`, unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "StaffChallenge",
        index: "StaffChallenge_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "StaffIdentity",
        index: "StaffIdentity_handle_key",
        columns: ["handle"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "StaffReadAudit",
        index: "StaffReadAudit_occurredAt_idx",
        columns: ["occurredAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "StaffSession",
        index: "StaffSession_accessHash_key",
        columns: ["accessHash"],
        extras: { unique: true },
      }),
      this.createIndex({
        schema: "public",
        table: "StaffSession",
        index: "StaffSession_expiresAt_idx",
        columns: ["expiresAt"],
      }),
      this.createIndex({
        schema: "public",
        table: "StaffSession",
        index: "StaffSession_staffId_idx",
        columns: ["staffId"],
      }),
      this.addForeignKey({
        schema: "public",
        table: "AppSession",
        foreignKey: {
          name: "AppSession_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "AppSession",
        foreignKey: {
          name: "AppSession_identityId_fkey",
          columns: ["identityId"],
          references: { schema: "public", table: "SignInIdentity", columns: ["id"] },
          onDelete: "setNull",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "DeletionStep",
        foreignKey: {
          name: "DeletionStep_requestId_fkey",
          columns: ["requestId"],
          references: { schema: "public", table: "DeletionRequest", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "DeletionSupportRequest",
        foreignKey: {
          name: "DeletionSupportRequest_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "HostedSync",
        foreignKey: {
          name: "HostedSync_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "HostedVersion",
        foreignKey: {
          name: "HostedVersion_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "HostedSync", columns: ["accountId"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "IdentityDeletionGuard",
        foreignKey: {
          name: "IdentityDeletionGuard_requestId_fkey",
          columns: ["requestId"],
          references: { schema: "public", table: "DeletionRequest", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "PendingSignInLink",
        foreignKey: {
          name: "PendingSignInLink_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "ProtectedChallenge",
        foreignKey: {
          name: "ProtectedChallenge_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "SignInIdentity",
        foreignKey: {
          name: "SignInIdentity_accountId_fkey",
          columns: ["accountId"],
          references: { schema: "public", table: "AppAccount", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "StaffPermissionGrant",
        foreignKey: {
          name: "StaffPermissionGrant_staffId_fkey",
          columns: ["staffId"],
          references: { schema: "public", table: "StaffIdentity", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
      this.addForeignKey({
        schema: "public",
        table: "StaffSession",
        foreignKey: {
          name: "StaffSession_staffId_fkey",
          columns: ["staffId"],
          references: { schema: "public", table: "StaffIdentity", columns: ["id"] },
          onDelete: "cascade",
          onUpdate: "cascade",
        },
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
