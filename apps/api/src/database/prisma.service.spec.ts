import { PrismaService } from './prisma.service';

import type { AppConfigService } from '../config/app-config.service';

const URL = 'postgresql://lamma:lamma@localhost:5442/lamma';

describe('PrismaService', () => {
  it('reads DATABASE_URL from the validated config', () => {
    const get = jest.fn().mockReturnValue(URL);

    const service = new PrismaService({ get } as unknown as AppConfigService);

    expect(get).toHaveBeenCalledWith('DATABASE_URL');
    expect(service.gameSnapshot).toBeDefined();
  });

  it('closes the pool on shutdown', async () => {
    const service = new PrismaService({ get: () => URL } as unknown as AppConfigService);
    const disconnect = jest.spyOn(service, '$disconnect').mockResolvedValue();

    await service.onModuleDestroy();

    expect(disconnect).toHaveBeenCalledTimes(1);
  });
});
