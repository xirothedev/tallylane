import { Module, type DynamicModule } from "@nestjs/common";
import { APP_GUARD } from "@nestjs/core";
import { ThrottlerGuard, ThrottlerModule } from "@nestjs/throttler";
import { AccessGuard } from "./access.guard.js";
import { IdentityController } from "./identity.controller.js";
import { IdentityService } from "./identity.service.js";
import { ProviderProofVerifier } from "./provider-proof.js";
import { SyntheticProofVerifier } from "./synthetic-proof.js";

import { SignInLinksController } from "./sign-in-links.controller.js";
import { SignInLinks } from "./sign-in-links.js";
import { AccountDeletionsController } from "../deletion/account-deletions.controller.js";
import { AccountDeletions } from "../deletion/account-deletions.js";
import {
  DeletionWorker,
  SYNTHETIC_CLEANUP,
  type SyntheticCleanup,
} from "../deletion/deletion-worker.js";
import { ProtectedProofs } from "./protected-proofs.js";
import { DeletionSupportRequests } from "../support/deletion-support-requests.js";
import { DeletionSupportRequestsController } from "../support/deletion-support-requests.controller.js";
import { StaffGoogleController } from "../staff/staff-google.controller.js";
import { StaffController } from "../staff/staff.controller.js";
import { StaffSessions } from "../staff/staff-sessions.js";
import { StaffSupport } from "../staff/staff-support.js";
import { SupportRetention } from "../support/support-retention.js";

@Module({
  imports: [ThrottlerModule.forRoot([{ ttl: 60_000, limit: 30 }])],
  controllers: [
    IdentityController,
    SignInLinksController,
    AccountDeletionsController,
    DeletionSupportRequestsController,
    StaffController,
    StaffGoogleController,
  ],
  providers: [
    IdentityService,
    AccountDeletions,
    DeletionWorker,
    ProtectedProofs,
    DeletionSupportRequests,
    StaffSessions,
    StaffSupport,
    SupportRetention,
    SignInLinks,
    SyntheticProofVerifier,
    ProviderProofVerifier,
    { provide: APP_GUARD, useClass: ThrottlerGuard },
    { provide: APP_GUARD, useClass: AccessGuard },
  ],
})
export class IdentityModule {
  static configure(cleanup?: SyntheticCleanup): DynamicModule {
    return {
      module: IdentityModule,
      providers: cleanup ? [{ provide: SYNTHETIC_CLEANUP, useValue: cleanup }] : [],
    };
  }
}
