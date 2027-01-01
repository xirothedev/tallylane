import { Module } from "@nestjs/common";
import { BankHubController } from "./bank-hub.controller.js";
import { BankHubPolicy } from "./bank-hub.policy.js";

@Module({
  controllers: [BankHubController],
  providers: [BankHubPolicy],
  exports: [BankHubPolicy],
})
export class BankHubModule {}
