import { Injectable } from '@nestjs/common';
import type { HealthResponse } from '@tallylane/contracts';

@Injectable()
export class AppService {
  health(): HealthResponse {
    return { status: 'ok', service: 'tallylane-api' };
  }
}
