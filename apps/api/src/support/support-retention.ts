import {
  Inject,
  Injectable,
  type BeforeApplicationShutdown,
  type OnApplicationBootstrap,
} from "@nestjs/common";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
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
    const results = await Promise.allSettled([
      this.database.deletionSupportRequest.deleteMany({
        where: {
          OR: [
            { closedAt: { lte: caseCutoff } },
            { status: "open", expiresAt: { lte: caseCutoff } },
          ],
        },
        limit: batchSize,
      }),
      this.database.staffReadAudit.deleteMany({
        where: { occurredAt: { lte: auditCutoff } },
        limit: batchSize,
      }),
      this.database.staffChallenge.deleteMany({
        where: { expiresAt: { lte: now } },
        limit: batchSize,
      }),
      this.database.staffSession.deleteMany({
        where: { expiresAt: { lte: now } },
        limit: batchSize,
      }),
    ]);
    if (results.some(({ status }) => status === "rejected")) {
      console.error(JSON.stringify({ event: "support_retention_unavailable" }));
    }
  }
}
