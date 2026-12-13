import { Injectable, type BeforeApplicationShutdown } from "@nestjs/common";

@Injectable()
export class ServingState implements BeforeApplicationShutdown {
  acceptingRequests = true;

  beforeApplicationShutdown(signal?: string) {
    this.acceptingRequests = false;
    if (signal) console.log(JSON.stringify({ event: "api_draining" }));
  }
}
