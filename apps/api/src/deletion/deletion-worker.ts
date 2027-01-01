import {
  Inject,
  Injectable,
  Optional,
  type BeforeApplicationShutdown,
  type OnApplicationBootstrap,
} from "@nestjs/common";
import { and, or } from "@prisma/orm-postgres/orm-client";
import type { Scalars } from "@prisma/orm-postgres/components/runtime";
import type { Models } from "../prisma/contract.d.js";
type DeletionStep = Scalars<Models.public_DeletionStep>;
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { HostedSyncService } from "../sync/hosted-sync.js";
import { ServingState } from "../http/serving-state.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import { ConnectorLinks } from "../connectors/connector-links.js";

export const SYNTHETIC_CLEANUP = Symbol("SYNTHETIC_CLEANUP");
export type SyntheticCleanup = (
  kind: Exclude<DeletionStep["kind"], "account_data">,
  stepId: string,
  signal: AbortSignal,
) => Promise<void>;

const leaseDuration = 30_000;
const maximumAttempts = 5;
const cleanupDeadline = 5_000;
const drainLimit = 12;

@Injectable()
export class DeletionWorker implements OnApplicationBootstrap, BeforeApplicationShutdown {
  private timer?: ReturnType<typeof setInterval>;
  private active?: Promise<void>;

  constructor(
    private readonly database: Database,
    private readonly serving: ServingState,
    private readonly hostedSync: HostedSyncService,
    private readonly connectors: ConnectorLinks,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
    @Optional() @Inject(SYNTHETIC_CLEANUP) private readonly cleanup?: SyntheticCleanup,
  ) {}

  onApplicationBootstrap() {
    if (!this.config.SYNTHETIC_PROOF_SECRET || !this.config.local) return;
    this.timer = setInterval(() => {
      if (this.active || !this.serving.acceptingRequests) return;
      this.active = this.runOne()
        .then(() => {})
        .catch(() => {
          console.error(JSON.stringify({ event: "deletion_worker_unavailable" }));
        })
        .finally(() => {
          this.active = undefined;
        });
    }, 100);
    this.timer.unref();
  }

  async beforeApplicationShutdown() {
    clearInterval(this.timer);
    await this.active;
  }

  /**
   * Runs the steps that are due now, for one request or for all of them; serverless
   * deployments have no background timer.
   */
  async drain(requestId?: string): Promise<void> {
    for (let count = 0; count < drainLimit; count += 1) {
      if (!(await this.runOne(requestId))) return;
    }
  }

  /** Gives steps that used up their attempts another round; the daily schedule calls this. */
  async requeueFailed() {
    await this.database.orm.public.DeletionStep.where({ state: "failed" }).updateAndCount({
      state: "queued",
      attempts: 0,
      nextAttemptAt: this.clock(),
    });
  }

  /** Runs one due step and reports whether there was one. */
  async runOne(requestId?: string): Promise<boolean> {
    if (!(await this.serving.readyForRequests())) return false;
    const now = this.clock();
    const leaseToken = crypto.randomUUID();
    const step = await retrySerializableTransaction(this.database, async (tx) => {
      const available = await tx.orm.public.DeletionStep.where((s) =>
        and(
          or(
            and(s.state.eq("queued"), s.nextAttemptAt.lte(now)),
            and(s.state.eq("running"), s.leaseUntil.lte(now)),
          ),
          or(
            s.kind.neq("account_data"),
            s.request.some((r) =>
              r.deletionSteps.none((st) =>
                and(st.kind.neq("account_data"), st.state.neq("completed")),
              ),
            ),
          ),
          s.request.some((r) => r.confirmedAt.isNotNull()),
          ...(requestId ? [s.requestId.eq(requestId)] : []),
        ),
      )
        .orderBy([(s) => s.nextAttemptAt.asc(), (s) => s.kind.asc(), (s) => s.id.asc()])
        .first();
      if (!available) return null;
      if (available.attempts >= maximumAttempts) {
        {
          const required5 = await tx.orm.public.DeletionStep.where({
            id: available.id,
          }).updateFirst({
            state: "failed",
            leaseUntil: null,
            leaseToken: null,
          });
          if (required5 === null) throw new Error("Record not found");
        }
        return "exhausted" as const;
      }
      const required4 = await tx.orm.public.DeletionStep.where({ id: available.id }).updateFirst(
        (s, { fns }) => ({
          state: "running" as const,
          leaseToken,
          leaseUntil: new Date(now.getTime() + leaseDuration),
          attempts: fns.raw`${s.attempts} + 1`.returns("pg/int4@1"),
        }),
      );
      if (required4 === null) throw new Error("Record not found");
      return required4;
    });
    if (!step) return false;
    // Marked as failed: there may be other due steps behind it.
    if (step === "exhausted") return true;

    try {
      if (step.kind !== "account_data" && this.cleanup) {
        const signal = AbortSignal.timeout(cleanupDeadline);
        await Promise.race([
          this.cleanup(step.kind, step.id, signal),
          new Promise<never>((_resolve, reject) => {
            signal.addEventListener("abort", () => reject(signal.reason), { once: true });
          }),
        ]);
      }
      if (step.kind !== "account_data") {
        const deadline = AbortSignal.timeout(cleanupDeadline);
        const request = await this.database.orm.public.DeletionRequest.select("accountId")
          .where({ id: step.requestId })
          .first();
        if (request === null) throw new Error("Record not found");
        if (step.kind === "provider_access") {
          await Promise.race([
            this.connectors.forget(request.accountId),
            new Promise<never>((_resolve, reject) => {
              deadline.addEventListener("abort", () => reject(deadline.reason), { once: true });
            }),
          ]);
        } else await this.hostedSync.purge(request.accountId, deadline);
      }
      await this.finish(step, leaseToken);
    } catch {
      await this.database.orm.public.DeletionStep.where({
        id: step.id,
        state: "running",
        leaseToken,
      }).updateAndCount({
        state: step.attempts >= maximumAttempts ? "failed" : "queued",
        leaseToken: null,
        leaseUntil: null,
        nextAttemptAt: new Date(this.clock().getTime() + 1_000 * 2 ** (step.attempts - 1)),
      });
    }
    return true;
  }

  private async finish(step: DeletionStep, leaseToken: string) {
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      const result = await tx.orm.public.DeletionStep.where({
        id: step.id,
        state: "running",
        leaseToken,
      }).updateAndCount({ state: "completed", leaseToken: null, leaseUntil: null });
      if (!result || step.kind !== "account_data") return;
      const request = await tx.orm.public.DeletionRequest.where({ id: step.requestId }).first();
      if (request === null) throw new Error("Record not found");
      await tx.orm.public.AppAccount.where({ id: request.accountId })
        .where((a) => a.deletionConfirmedAt.isNotNull())
        .deleteAll();
      await tx.orm.public.IdentityDeletionGuard.where({ requestId: request.id }).updateAndCount({
        releasedAt: now,
      });
      {
        const required1 = await tx.orm.public.DeletionRequest.where({ id: request.id }).updateFirst(
          {
            completedAt: now,
          },
        );
        if (required1 === null) throw new Error("Record not found");
      }
    });
  }
}
