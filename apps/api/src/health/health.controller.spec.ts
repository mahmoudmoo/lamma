import { Test } from '@nestjs/testing';

import { HealthController } from './health.controller';
import { HealthService } from './health.service';

describe('HealthController', () => {
  it('returns what the service reports', async () => {
    const check = jest.fn().mockReturnValue({ status: 'ok', version: 'abc' });
    const moduleRef = await Test.createTestingModule({
      controllers: [HealthController],
      providers: [{ provide: HealthService, useValue: { check } }],
    }).compile();

    expect(moduleRef.get(HealthController).check()).toEqual({ status: 'ok', version: 'abc' });
    expect(check).toHaveBeenCalledTimes(1);
  });
});
