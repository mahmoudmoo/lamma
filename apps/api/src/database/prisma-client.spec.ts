import { PrismaPg } from '@prisma/adapter-pg';

import { POOL_OPTIONS, createPrismaClient, prismaClientOptions } from './prisma-client';

const URL = 'postgresql://lamma:lamma@localhost:5442/lamma';

describe('prismaClientOptions', () => {
  it('uses the pg driver adapter with a bounded pool wait', () => {
    const { adapter } = prismaClientOptions(URL);

    expect(adapter).toBeInstanceOf(PrismaPg);
    expect(POOL_OPTIONS.connectionTimeoutMillis).toBeGreaterThan(0);
  });
});

describe('createPrismaClient', () => {
  it('builds a client without connecting', async () => {
    const client = createPrismaClient(URL);

    expect(typeof client.$connect).toBe('function');
    await client.$disconnect();
  });
});
