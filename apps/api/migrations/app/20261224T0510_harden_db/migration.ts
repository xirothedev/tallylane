#!/usr/bin/env -S node
import type { Contract as Start } from "../../snapshots/1628f1924560d3743d2700ae460e0df325ed62d792fa807eb8ed0f20878c7e28/contract";
import startContract from "../../snapshots/1628f1924560d3743d2700ae460e0df325ed62d792fa807eb8ed0f20878c7e28/contract.json" with { type: "json" };
import type { Contract as End } from "../../snapshots/bb9cc9f3d6227dabb1fd3707225eaec95292a286aab3944a72fb0c731d073ef4/contract";
import endContract from "../../snapshots/bb9cc9f3d6227dabb1fd3707225eaec95292a286aab3944a72fb0c731d073ef4/contract.json" with { type: "json" };
import { Migration, MigrationCLI, sql } from "@prisma/orm-postgres/migration";

export default class M extends Migration<Start, End> {
  override readonly startContractJson = startContract;
  override readonly endContractJson = endContract;

  override get operations() {
    return [
      this.dropCheckConstraint({
        schema: "public",
        table: "DeletionSupportRequest",
        constraint: "DeletionSupportRequest_closure",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "HostedSync",
        constraint: "HostedSync_revision_check",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "HostedVersion_check",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "HostedVersion_kind_check",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "HostedVersion_state_check",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "OperationsIncident",
        constraint: "OperationsIncident_valid",
      }),
      this.dropCheckConstraint({
        schema: "public",
        table: "RolloutRevision",
        constraint: "RolloutRevision_valid",
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "AppSession",
        constraint: "app_session_credentials_ef902880",
        expression: sql`"accessHash" <> '' AND "refreshHash" <> '' AND "accessExpiresAt" <= "refreshExpiresAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "AuthChallenge",
        constraint: "auth_challenge_valid_62c76d30",
        expression: sql`nonce <> '' AND "expiresAt" >= "createdAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionRecovery",
        constraint: "deletion_recovery_digest_non_empty_44d31f99",
        expression: sql`digest <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionRequest",
        constraint: "deletion_request_completion_order_6c376845",
        expression: sql`"completedAt" IS NULL OR "confirmedAt" IS NULL OR "completedAt" >= "confirmedAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionStep",
        constraint: "deletion_step_attempts_non_negative_b3d879c1",
        expression: sql`attempts >= 0`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionStep",
        constraint: "deletion_step_lease_pair_1e3a09ac",
        expression: sql`("leaseToken" IS NULL) = ("leaseUntil" IS NULL)`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionSupportRequest",
        constraint: "deletion_support_request_closure_49d354d1",
        expression: sql`((status = 'open'::"SupportRequestStatus") = ("closedAt" IS NULL))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionSupportRequest",
        constraint: "deletion_support_request_closure_order_9536064a",
        expression: sql`"closedAt" IS NULL OR "closedAt" >= "openedAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionSupportRequest",
        constraint: "deletion_support_request_expiry_order_441b6124",
        expression: sql`"openedAt" <= "expiresAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "DeletionSupportRequest",
        constraint: "deletion_support_request_verification_order_b5dd2646",
        expression: sql`"verificationExpiresAt" IS NULL OR "verificationExpiresAt" <= "expiresAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "HostedSync",
        constraint: "hosted_sync_revision_non_negative_9f592808",
        expression: sql`(revision >= 0)`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "hosted_version_kind_enum_39aef25f",
        expression: sql`((kind)::text = ANY ((ARRAY['transactions'::character varying, 'spending_accounts'::character varying])::text[]))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "hosted_version_pending_revision_48145d80",
        expression: sql`(((state)::text = ANY ((ARRAY['pending'::character varying, 'discarded'::character varying])::text[])) = (revision IS NULL))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "hosted_version_revisions_860da2d0",
        expression: sql`"baseRevision" >= 0 AND (revision IS NULL OR revision > 0)`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "HostedVersion",
        constraint: "hosted_version_state_enum_72dce35c",
        expression: sql`((state)::text = ANY ((ARRAY['pending'::character varying, 'current'::character varying, 'conflict'::character varying, 'deleted'::character varying, 'discarded'::character varying])::text[]))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "IdentityDeletionGuard",
        constraint: "identity_deletion_guard_candidate_2f128463",
        expression: sql`"candidateKey" <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "OperationsIncident",
        constraint: "operations_incident_time_order_05e70017",
        expression: sql`"openedAt" <= "updatedAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "OperationsIncident",
        constraint: "operations_incident_valid_fd731135",
        expression: sql`(((status)::text = ANY ((ARRAY['investigating'::character varying, 'monitoring'::character varying, 'resolved'::character varying])::text[])) AND ((dependency)::text = ANY ((ARRAY['api'::character varying, 'database'::character varying, 'identity'::character varying, 'diagnostics'::character varying, 'sync'::character varying])::text[])))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "PendingSignInLink",
        constraint: "pending_sign_in_link_candidate_2f128463",
        expression: sql`"candidateKey" <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "ProtectedChallenge",
        constraint: "protected_challenge_valid_62c76d30",
        expression: sql`nonce <> '' AND "expiresAt" >= "createdAt"`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "RolloutRevision",
        constraint: "rollout_revision_digest_non_empty_9518c44b",
        expression: sql`"requestDigest" IS NULL OR "requestDigest" <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "RolloutRevision",
        constraint: "rollout_revision_valid_5d14552e",
        expression: sql`((revision > 0) AND (enabled = ("expiresAt" IS NOT NULL)) AND ((capability)::text = ANY ((ARRAY['google_sign_in'::character varying, 'remote_diagnostics'::character varying, 'hosted_sync'::character varying])::text[])) AND ((reason)::text = ANY ((ARRAY['release_validation'::character varying, 'incident_response'::character varying, 'restore_previous'::character varying])::text[])))`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "SignInIdentity",
        constraint: "sign_in_identity_non_empty_d74eb145",
        expression: sql`issuer <> '' AND subject <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "StaffChallenge",
        constraint: "staff_challenge_nonce_non_empty_4120976e",
        expression: sql`nonce <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "StaffIdentity",
        constraint: "staff_identity_handle_non_empty_f35c5f47",
        expression: sql`handle <> ''`,
      }),
      this.addCheckConstraint({
        schema: "public",
        table: "StaffSession",
        constraint: "staff_session_access_hash_non_empty_b5e9541f",
        expression: sql`"accessHash" <> ''`,
      }),
    ];
  }
}

MigrationCLI.run(import.meta.url, M);
