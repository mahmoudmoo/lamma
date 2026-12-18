import { Controller, Get } from '@nestjs/common';

import type { HealthResponse } from '@lamma/shared';

import { Public } from '../auth/decorators/public.decorator';
import { HealthService } from './health.service';

/**
 * Public, unauthenticated liveness endpoint (uptime monitors and the deploy smoke test call it).
 * It exposes no internal state beyond the build id.
 */
@Public()
@Controller('health')
export class HealthController {
  constructor(private readonly health: HealthService) {}

  /** Liveness and the deployed build (`version`). */
  @Get()
  check(): HealthResponse {
    return this.health.check();
  }
}
