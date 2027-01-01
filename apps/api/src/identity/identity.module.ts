import { Module, type DynamicModule } from "@nestjs/common";
import { APP_GUARD } from "@nestjs/core";
import { ThrottlerGuard, ThrottlerModule } from "@nestjs/throttler";
import { AccessGuard } from "./access.guard.js";
import { clientAddress } from "../http/client-address.js";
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
import { HostedSyncController } from "../sync/hosted-sync.controller.js";
import { HostedSyncService } from "../sync/hosted-sync.js";
import { EncryptedObjectStore } from "../sync/encrypted-object-store.js";
import { MaintenanceController } from "../operations/maintenance.controller.js";
import { OperationsController } from "../operations/operations.controller.js";
import { Operations } from "../operations/operations.js";
import { DiagnosticsController } from "../diagnostics/diagnostics.controller.js";
import { SupportRetention } from "../support/support-retention.js";
import { CloudAutomationController } from "../automation/cloud-automation.controller.js";
import { ConnectorLinks } from "../connectors/connector-links.js";
import { createConnectorAuthorizer } from "../connectors/connector-authorizer.js";
import { ConnectorsController } from "../connectors/connectors.controller.js";
import type { ApiConfiguration } from "../configuration.js";
import {
  SYNTHETIC_AUTOMATION_MODEL,
  type SyntheticAutomationModel,
} from "../automation/automation-model.js";
import { SubqAutomationModel } from "../automation/llm-automation.provider.js";
import type { LlmConfiguration } from "../llm-configuration.js";

@Module({
  controllers: [
    IdentityController,
    SignInLinksController,
    AccountDeletionsController,
    DeletionSupportRequestsController,
    StaffController,
    StaffGoogleController,
    DiagnosticsController,
    OperationsController,
    MaintenanceController,
    HostedSyncController,
    CloudAutomationController,
    ConnectorsController,
  ],
  providers: [
    IdentityService,
    Operations,
    HostedSyncService,
    EncryptedObjectStore,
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
  static configure(
    behindVercel: boolean,
    cleanup: SyntheticCleanup | undefined,
    automationModel: SyntheticAutomationModel | undefined,
    llm: LlmConfiguration | undefined,
    config: ApiConfiguration,
  ): DynamicModule {
    return {
      module: IdentityModule,
      imports: [
        ThrottlerModule.forRoot({
          throttlers: [{ ttl: 60_000, limit: 30 }],
          getTracker: clientAddress(behindVercel),
        }),
      ],
      providers: [
        {
          provide: ConnectorLinks,
          useFactory: () =>
            new ConnectorLinks(createConnectorAuthorizer(config), config.CONNECTOR_LINK_STORE),
        },
        ...(cleanup ? [{ provide: SYNTHETIC_CLEANUP, useValue: cleanup }] : []),
        ...(automationModel
          ? [{ provide: SYNTHETIC_AUTOMATION_MODEL, useValue: automationModel }]
          : llm
            ? [
                SubqAutomationModel,
                { provide: SYNTHETIC_AUTOMATION_MODEL, useExisting: SubqAutomationModel },
              ]
            : []),
      ],
    };
  }
}
