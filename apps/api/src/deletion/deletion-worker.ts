import {
  Inject,
  Injectable,
  Optional,
  type BeforeApplicationShutdown,
  type OnApplicationBootstrap,
} from "@nestjs/common";
import type { DeletionStep } from "../generated/prisma/client.js";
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

export const SYNTHETIC_CLEANUP = Symbol("SYNTHETIC_CLEANUP");
export type SyntheticCleanup = (
  kind: Exclude<DeletionStep["kind"], "account_data">,
  stepId: string,
  signal: AbortSignal,
) => Promise<void>;

const leaseDuration = 30_000;
const maximumAttempts = 5;
const cleanupDeadline = 5_000;

@Injectable()
export class DeletionWorker implements OnApplicationBootstrap, BeforeApplicationShutdown {
  private timer?: ReturnType<typeof setInterval>;
  private active?: Promise<void>;

  constructor(
    private readonly database: Database,
    private readonly serving: ServingState,
    private readonly hostedSync: HostedSyncService,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
    @Optional() @Inject(SYNTHETIC_CLEANUP) private readonly cleanup?: SyntheticCleanup,
  ) {}

  onApplicationBootstrap() {
    if (!this.config.SYNTHETIC_PROOF_SECRET || !this.config.local) return;
    this.timer = setInterval(() => {
      if (this.active || !this.serving.acceptingRequests) return;
      this.active = this.runOne()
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

  async runOne(): Promise<void> {
    if (!(await this.serving.readyForRequests())) return;
    const now = this.clock();
    const leaseToken = crypto.randomUUID();
    const step = await retrySerializableTransaction(this.database, async (tx) => {
      const available = await tx.deletionStep.findFirst({
        where: {
          OR: [
            { state: "queued", nextAttemptAt: { lte: now } },
            { state: "running", leaseUntil: { lte: now } },
          ],
          AND: [
            {
              OR: [
                { kind: { not: "account_data" } },
                {
                  request: {
                    steps: { none: { kind: { not: "account_data" }, state: { not: "completed" } } },
                  },
                },
              ],
            },
          ],
          request: { confirmedAt: { not: null } },
        },
        orderBy: [{ nextAttemptAt: "asc" }, { kind: "asc" }, { id: "asc" }],
      });
      if (!available) return null;
      if (available.attempts >= maximumAttempts) {
        await tx.deletionStep.update({
          where: { id: available.id },
          data: { state: "failed", leaseUntil: null, leaseToken: null },
        });
        return null;
      }
      return tx.deletionStep.update({
        where: { id: available.id },
        data: {
          state: "running",
          leaseToken,
          leaseUntil: new Date(now.getTime() + leaseDuration),
          attempts: { increment: 1 },
        },
      });
    });
    if (!step) return;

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
      if (step.kind === "hosted_storage") {
        const request = await this.database.deletionRequest.findUniqueOrThrow({
          where: { id: step.requestId },
          select: { accountId: true },
        });
        await this.hostedSync.purge(request.accountId, AbortSignal.timeout(cleanupDeadline));
      }
      await this.finish(step, leaseToken);
    } catch {
      await this.database.deletionStep.updateMany({
        where: { id: step.id, state: "running", leaseToken },
        data: {
          state: step.attempts >= maximumAttempts ? "failed" : "queued",
          leaseToken: null,
          leaseUntil: null,
          nextAttemptAt: new Date(this.clock().getTime() + 1_000 * 2 ** (step.attempts - 1)),
        },
      });
    }
  }

  private async finish(step: DeletionStep, leaseToken: string) {
    await retrySerializableTransaction(this.database, async (tx) => {
      const now = this.clock();
      const result = await tx.deletionStep.updateMany({
        where: { id: step.id, state: "running", leaseToken },
        data: { state: "completed", leaseToken: null, leaseUntil: null },
      });
      if (!result.count || step.kind !== "account_data") return;
      const request = await tx.deletionRequest.findUniqueOrThrow({ where: { id: step.requestId } });
      await tx.appAccount.deleteMany({
        where: { id: request.accountId, deletionConfirmedAt: { not: null } },
      });
      await tx.identityDeletionGuard.updateMany({
        where: { requestId: request.id },
        data: { releasedAt: now },
      });
      await tx.deletionRequest.update({ where: { id: request.id }, data: { completedAt: now } });
    });
  }
}
