import { GameSnapshotRepository, SnapshotVersionConflictError } from './game-snapshot.repository';

import type { PrismaService } from '../database/prisma.service';

const MATCH_ID = '6f1c2d3e-4b5a-4c6d-8e7f-9a0b1c2d3e4f';

function repositoryWith(gameSnapshot: Record<string, jest.Mock>): GameSnapshotRepository {
  return new GameSnapshotRepository({ gameSnapshot } as unknown as PrismaService);
}

describe('GameSnapshotRepository', () => {
  it('creates the first snapshot of a match', async () => {
    const created = { id: 's1', matchId: MATCH_ID, version: 0 };
    const create = jest.fn().mockResolvedValue(created);

    await expect(repositoryWith({ create }).create(MATCH_ID, { phase: 'call' })).resolves.toBe(
      created,
    );
    expect(create).toHaveBeenCalledWith({ data: { matchId: MATCH_ID, state: { phase: 'call' } } });
  });

  it('finds a snapshot by match', async () => {
    const findUnique = jest.fn().mockResolvedValue(null);

    await expect(repositoryWith({ findUnique }).findByMatch(MATCH_ID)).resolves.toBeNull();
    expect(findUnique).toHaveBeenCalledWith({ where: { matchId: MATCH_ID } });
  });

  describe('save', () => {
    it('writes only against the expected version and returns the next one', async () => {
      const updateMany = jest.fn().mockResolvedValue({ count: 1 });

      await expect(repositoryWith({ updateMany }).save(MATCH_ID, { trick: 2 }, 4)).resolves.toBe(5);
      expect(updateMany).toHaveBeenCalledWith({
        where: { matchId: MATCH_ID, version: 4 },
        data: { state: { trick: 2 }, version: { increment: 1 } },
      });
    });

    it('throws a typed conflict when the snapshot moved on', async () => {
      const updateMany = jest.fn().mockResolvedValue({ count: 0 });

      const error: unknown = await repositoryWith({ updateMany })
        .save(MATCH_ID, {}, 4)
        .catch((e: unknown) => e);

      expect(error).toBeInstanceOf(SnapshotVersionConflictError);
      expect(error).toMatchObject({
        name: 'SnapshotVersionConflictError',
        matchId: MATCH_ID,
        expectedVersion: 4,
      });
    });
  });
});
