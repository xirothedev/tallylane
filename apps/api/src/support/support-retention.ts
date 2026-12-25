import {
  Inject,
  Injectable,
  type BeforeApplicationShutdown,
  type OnApplicationBootstrap,
} from "@nestjs/common";
import { and, or } from "@prisma/orm-postgres/orm-client";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { HostedSyncService } from "../sync/hosted-sync.js";
import { ServingState } from "../http/serving-state.js";
import { closedCaseRetention } from "./deletion-support-requests.js";

const auditRetention = 30 * 24 * 60 * 60 * 1_000;
const batchSize = 100;

@Injectable()
export class SupportRetention implements OnApplicationBootstrap, BeforeApplicationShutdown {
  private timer?: ReturnType<typeof setInterval>;
  private active?: Promise<void>;

  constructor(
    private readonly database: Database,
    private readonly serving: ServingState,
    private readonly hostedSync: HostedSyncService,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  onApplicationBootstrap() {
    if (
      !this.config.local ||
      !(
        this.config.SYNTHETIC_PROOF_SECRET ||
        this.config.SYNTHETIC_STAFF_PROOF_SECRET ||
        this.config.STAFF_GOOGLE_CLIENT_ID
      )
    )
      return;
    this.timer = setInterval(() => {
      if (this.active || !this.serving.acceptingRequests) return;
      this.active = this.purge()
        .catch(() => console.error(JSON.stringify({ event: "support_retention_unavailable" })))
        .finally(() => {
          this.active = undefined;
        });
    }, 1_000);
    this.timer.unref();
  }

  async beforeApplicationShutdown() {
    clearInterval(this.timer);
    await this.active;
  }

  async purge() {
    if (!(await this.serving.readyForRequests())) return;
    const now = this.clock();
    const caseCutoff = new Date(now.getTime() - closedCaseRetention);
    const auditCutoff = new Date(now.getTime() - auditRetention);
    const expiredCases = await this.database.orm.public.DeletionSupportRequest.where((r) =>
      or(r.closedAt.lte(caseCutoff), and(r.status.eq("open"), r.expiresAt.lte(caseCutoff))),
    )
      .select("id")
      .limit(batchSize)
      .all();
    const expiredAudits = await this.database.orm.public.StaffReadAudit.where((a) =>
      a.occurredAt.lte(auditCutoff),
    )
      .select("id")
      .limit(batchSize)
      .all();
    const expiredRollouts = await this.database.orm.public.RolloutRevision.where((r) =>
      and(r.changedAt.lte(auditCutoff), r.staffId.isNotNull()),
    )
      .select("id")
      .limit(batchSize)
      .all();
    const expiredStaffChallenges = await this.database.orm.public.StaffChallenge.where((c) =>
      c.expiresAt.lte(now),
    )
      .select("id")
      .limit(batchSize)
      .all();
    const expiredStaffSessions = await this.database.orm.public.StaffSession.where((s) =>
      s.expiresAt.lte(now),
    )
      .select("id")
      .limit(batchSize)
      .all();
    const results = await Promise.allSettled([
      ...(expiredCases.length
        ? [
            this.database.orm.public.DeletionSupportRequest.where((r) =>
              r.id.in(expiredCases.map((r) => r.id)),
            ).deleteAll(),
          ]
        : []),
      ...(expiredAudits.length
        ? [
            this.database.orm.public.StaffReadAudit.where((a) =>
              a.id.in(expiredAudits.map((r) => r.id)),
            ).deleteAll(),
          ]
        : []),
      ...(expiredRollouts.length
        ? [
            this.database.orm.public.RolloutRevision.where((r) =>
              r.id.in(expiredRollouts.map((r) => r.id)),
            ).updateAndCount({
              staffId: null,
              requestKey: null,
              requestDigest: null,
              reason: null,
            }),
          ]
        : []),
      this.hostedSync.purgeInactiveVersions(),
      ...(expiredStaffChallenges.length
        ? [
            this.database.orm.public.StaffChallenge.where((c) =>
              c.id.in(expiredStaffChallenges.map((r) => r.id)),
            ).deleteAll(),
          ]
        : []),
      ...(expiredStaffSessions.length
        ? [
            this.database.orm.public.StaffSession.where((s) =>
              s.id.in(expiredStaffSessions.map((r) => r.id)),
            ).deleteAll(),
          ]
        : []),
    ]);
    if (results.some(({ status }) => status === "rejected")) {
      throw new Error("Retention batch was incomplete");
    }
  }
}
