import { Module } from "@nestjs/common";
import { DeterministicDetector } from "./deterministic-detector.js";
import { NewmeanDetector } from "./pii-detector.js";
import { RedactionService } from "./redaction.service.js";

@Module({
  providers: [NewmeanDetector, DeterministicDetector, RedactionService],
  exports: [RedactionService],
})
export class RedactionModule {}
