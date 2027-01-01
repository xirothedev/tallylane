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

async function purgeBatch(
  expired: PromiseLike<{ id: string }[]>,
  remove: (ids: string[]) => PromiseLike<unknown>,
) {
  const ids = (await expired).map(({ id }) => id);
  if (ids.length > 0) await remove(ids);
}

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
        this.config.ADMIN_EMAILS.length > 0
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
    const { public: tables } = this.database.orm;
    const results = await Promise.allSettled([
      purgeBatch(
        tables.DeletionSupportRequest.where((r) =>
          or(r.closedAt.lte(caseCutoff), and(r.status.eq("open"), r.expiresAt.lte(caseCutoff))),
        )
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.DeletionSupportRequest.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.StaffReadAudit.where((a) => a.occurredAt.lte(auditCutoff))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.StaffReadAudit.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.RolloutRevision.where((r) =>
          and(r.changedAt.lte(auditCutoff), r.staffId.isNotNull()),
        )
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) =>
          tables.RolloutRevision.where((r) => r.id.in(ids)).updateAndCount({
            staffId: null,
            requestKey: null,
            requestDigest: null,
            reason: null,
          }),
      ),
      this.hostedSync.purgeInactiveVersions(),
      purgeBatch(
        tables.StaffChallenge.where((c) => c.expiresAt.lte(now))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.StaffChallenge.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.StaffSession.where((s) => s.expiresAt.lte(now))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.StaffSession.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.AuthChallenge.where((c) => c.expiresAt.lte(now))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.AuthChallenge.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.ProtectedChallenge.where((c) => c.expiresAt.lte(now))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.ProtectedChallenge.where((r) => r.id.in(ids)).deleteAll(),
      ),
      purgeBatch(
        tables.AppSession.where((s) => s.refreshExpiresAt.lte(now))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.AppSession.where((r) => r.id.in(ids)).deleteAll(),
      ),
      // The provider identity goes at expiry; the bare outcome stays readable a little longer.
      purgeBatch(
        tables.PendingSignInLink.where((l) => and(l.status.eq("pending"), l.expiresAt.lte(now)))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) =>
          tables.PendingSignInLink.where((l) =>
            and(l.id.in(ids), l.status.eq("pending")),
          ).updateAndCount({ status: "expired", issuer: null, subject: null }),
      ),
      purgeBatch(
        tables.PendingSignInLink.where((l) => l.expiresAt.lte(caseCutoff))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) => tables.PendingSignInLink.where((r) => r.id.in(ids)).deleteAll(),
      ),
      // Confirmed requests are the evidence a restored database is reconciled against.
      purgeBatch(
        tables.DeletionRequest.where((r) => and(r.confirmedAt.isNull(), r.expiresAt.lte(now)))
          .select("id")
          .limit(batchSize)
          .all(),
        (ids) =>
          tables.DeletionRequest.where((r) =>
            and(r.id.in(ids), r.confirmedAt.isNull()),
          ).deleteAll(),
      ),
    ]);
    if (results.some(({ status }) => status === "rejected")) {
      throw new Error("Retention batch was incomplete");
    }
  }
}
