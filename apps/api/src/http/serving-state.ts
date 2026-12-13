import { Inject, Injectable, type BeforeApplicationShutdown } from "@nestjs/common";

import { Database } from "../database.js";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";

@Injectable()
export class ServingState implements BeforeApplicationShutdown {
  acceptingRequests = true;

  constructor(
    private readonly database: Database,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
  ) {}

  async readyForRequests() {
    if (!this.acceptingRequests) return false;
    const digest = this.config.DELETION_RECOVERY_DIGEST;
    if (!digest) return this.config.DELETION_RECOVERY_MODE !== "restore";
    const reconciled = await this.database.deletionRecovery.findUnique({
      where: { digest },
      select: { digest: true },
    });
    return this.acceptingRequests && reconciled !== null;
  }

  beforeApplicationShutdown(signal?: string) {
    this.acceptingRequests = false;
    if (signal) console.log(JSON.stringify({ event: "api_draining" }));
  }
}
