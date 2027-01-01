import { Module } from "@nestjs/common";
import { AccountDataController } from "./account-data.controller.js";
import { AccountDataService } from "./account-data.service.js";
import { AttachmentsController } from "./attachments.controller.js";
import { AttachmentsService } from "./attachments.service.js";
import { ManualTransactionsController } from "./manual-transactions.controller.js";
import { ManualTransactionsService } from "./manual-transactions.service.js";

@Module({
  controllers: [AccountDataController, AttachmentsController, ManualTransactionsController],
  providers: [AccountDataService, AttachmentsService, ManualTransactionsService],
})
export class AccountDataModule {}
