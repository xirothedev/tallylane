import { Module } from "@nestjs/common";
import { Database } from "../database.js";
import { SepayConnections } from "./sepay-connections.service.js";
import { PostgresSepayStore } from "./sepay.postgres-store.js";
import { SepayController } from "./sepay.controller.js";
import { SepayService } from "./sepay.service.js";
import { SEPAY_STORE } from "./sepay.store.js";

@Module({
  controllers: [SepayController],
  providers: [
    SepayService,
    SepayConnections,
    {
      provide: SEPAY_STORE,
      inject: [Database],
      useFactory: (database: Database) => new PostgresSepayStore(database),
    },
  ],
  exports: [SepayService, SepayConnections],
})
export class SepayModule {}
