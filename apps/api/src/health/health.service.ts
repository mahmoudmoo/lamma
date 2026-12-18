import { Injectable } from '@nestjs/common';

import { type HealthResponse, HealthResponseSchema } from '@lamma/shared';

import { version as packageVersion } from '../../package.json';
import { AppConfigService } from '../config/app-config.service';

/** Liveness information for the deploy smoke test and uptime monitors. */
@Injectable()
export class HealthService {
  /**
   * The deploy workflow polls `/health` until `version` equals the commit it just deployed, so a
   * deployed build reports its commit SHA (`APP_VERSION`). Local runs have no SHA and report the
   * package version instead.
   */
  private readonly version: string;

  constructor(config: AppConfigService) {
    this.version = config.get('APP_VERSION') ?? packageVersion;
  }

  /**
   * Liveness only — touches nothing external, so a slow dependency cannot make the process look
   * dead. Parsed through the shared schema so the endpoint can never drift from the contract.
   */
  check(): HealthResponse {
    return HealthResponseSchema.parse({ status: 'ok', version: this.version });
  }
}
