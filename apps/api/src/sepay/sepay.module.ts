import { Module } from "@nestjs/common";
import { SepayController } from "./sepay.controller.js";
import { SepayService } from "./sepay.service.js";
import { InMemorySepayStore, SEPAY_STORE } from "./sepay.store.js";

@Module({
  controllers: [SepayController],
  providers: [SepayService, { provide: SEPAY_STORE, useClass: InMemorySepayStore }],
  exports: [SepayService],
})
export class SepayModule {}
