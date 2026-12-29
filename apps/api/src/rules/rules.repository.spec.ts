import { Prisma } from '../generated/prisma/client';
import { RulesRepository } from './rules.repository';

import type { PrismaService } from '../database/prisma.service';

const ME = '11111111-1111-4111-8111-111111111111';

function setup() {
  const prisma = {
    user: {
      findUnique: jest.fn().mockResolvedValue(null),
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
    },
  };
  return { prisma, repository: new RulesRepository(prisma as unknown as PrismaService) };
}

describe('RulesRepository', () => {
  it('reads a stored default, null for the standard rules and undefined for no account', async () => {
    const { prisma, repository } = setup();
    prisma.user.findUnique
      .mockResolvedValueOnce({ defaultRuleConfig: { rounds: 9 } })
      .mockResolvedValueOnce({ defaultRuleConfig: null });

    await expect(repository.defaultOf(ME, 'ESTIMATION')).resolves.toEqual({ rounds: 9 });
    await expect(repository.defaultOf(ME, 'ESTIMATION')).resolves.toBeNull();
    await expect(repository.defaultOf(ME, 'ESTIMATION')).resolves.toBeUndefined();
    expect(prisma.user.findUnique).toHaveBeenCalledWith({
      where: { id: ME },
      select: { defaultRuleConfig: true },
    });
  });

  it('keeps each game in its own column (LAM-74)', async () => {
    const { prisma, repository } = setup();
    prisma.user.findUnique.mockResolvedValueOnce({ defaultTarneebRules: { targetScore: 41 } });

    await expect(repository.defaultOf(ME, 'TARNEEB')).resolves.toEqual({ targetScore: 41 });
    await repository.saveDefault(ME, 'TARNEEB', { targetScore: 61 });

    expect(prisma.user.findUnique).toHaveBeenCalledWith({
      where: { id: ME },
      select: { defaultTarneebRules: true },
    });
    expect(prisma.user.updateMany).toHaveBeenCalledWith({
      where: { id: ME },
      data: { defaultTarneebRules: { targetScore: 61 } },
    });
  });

  it('saves and clears a default, and reports a missing account', async () => {
    const { prisma, repository } = setup();
    prisma.user.updateMany.mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 0 });

    await expect(repository.saveDefault(ME, 'ESTIMATION', { rounds: 9 })).resolves.toBe(true);
    await expect(repository.saveDefault(ME, 'ESTIMATION', null)).resolves.toBe(false);
    expect(prisma.user.updateMany).toHaveBeenNthCalledWith(1, {
      where: { id: ME },
      data: { defaultRuleConfig: { rounds: 9 } },
    });
    expect(prisma.user.updateMany).toHaveBeenNthCalledWith(2, {
      where: { id: ME },
      data: { defaultRuleConfig: Prisma.DbNull },
    });
  });
});
