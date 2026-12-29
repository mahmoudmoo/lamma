import { Prisma } from '../generated/prisma/client';
import { HistoryRepository } from './history.repository';

import type { PrismaService } from '../database/prisma.service';

const ME = '11111111-1111-4111-8111-111111111111';
const M1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

function setup() {
  const prisma = {
    match: {
      findMany: jest.fn().mockResolvedValue([]),
      findFirst: jest.fn().mockResolvedValue(null),
    },
  };
  return { prisma, repository: new HistoryRepository(prisma as unknown as PrismaService) };
}

describe('HistoryRepository', () => {
  it('lists finished matches of a player newest first, after a cursor', async () => {
    const { prisma, repository } = setup();
    const endedAt = new Date('2026-12-18T16:40:00.000Z');

    await repository.finishedOf(ME, null, 21);
    await repository.finishedOf(ME, { endedAt, id: M1 }, 6);

    const [first, second] = prisma.match.findMany.mock.calls.map(
      (call: unknown[]) => call[0] as { where: object; take: number; orderBy: unknown },
    );
    expect(first).toMatchObject({
      where: {
        players: { some: { userId: ME } },
        endedAt: { not: null },
        finalScores: { not: Prisma.DbNull },
      },
      orderBy: [{ endedAt: 'desc' }, { id: 'desc' }],
      take: 21,
    });
    expect(first?.where).not.toHaveProperty('OR');
    expect(second).toMatchObject({
      where: { OR: [{ endedAt: { lt: endedAt } }, { endedAt, id: { lt: M1 } }] },
      take: 6,
    });
  });

  it('finds a match with its rounds only through a seat of the player', async () => {
    const { prisma, repository } = setup();

    await expect(repository.findForPlayer(M1, ME)).resolves.toBeNull();

    expect(prisma.match.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: M1, players: { some: { userId: ME } } },
        select: expect.objectContaining({ gameType: true }) as unknown,
      }),
    );
  });
});
