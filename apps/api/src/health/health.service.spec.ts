import { version as packageVersion } from '../../package.json';
import { HealthService } from './health.service';

import type { AppConfigService } from '../config/app-config.service';

function serviceWith(appVersion: string | undefined): HealthService {
  const config = { get: jest.fn().mockReturnValue(appVersion) };
  return new HealthService(config as unknown as AppConfigService);
}

describe('HealthService', () => {
  it('reports the deployed commit SHA', () => {
    expect(serviceWith('3f2c1ab').check()).toEqual({ status: 'ok', version: '3f2c1ab' });
  });

  it('falls back to the package version when no SHA is configured', () => {
    expect(serviceWith(undefined).check()).toEqual({ status: 'ok', version: packageVersion });
  });
});
