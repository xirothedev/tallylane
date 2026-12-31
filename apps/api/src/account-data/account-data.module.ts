import { Module } from "@nestjs/common";
import { AccountDataController } from "./account-data.controller.js";
import { AccountDataService } from "./account-data.service.js";
import { AttachmentsController } from "./attachments.controller.js";
import { AttachmentsService } from "./attachments.service.js";

@Module({
  controllers: [AccountDataController, AttachmentsController],
  providers: [AccountDataService, AttachmentsService],
})
export class AccountDataModule {}
