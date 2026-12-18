import {
  GameSnapshotRepository,
  SnapshotVersionConflictError,
} from '../../src/game/game-snapshot.repository';
import { useTestDatabase } from '../db';
import { createMatch, createRoom, createUser } from '../factories';

import type { PrismaService } from '../../src/database/prisma.service';

describe('GameSnapshotRepository (integration)', () => {
  const db = useTestDatabase();
  let repository: GameSnapshotRepository;
  let matchId: string;

  beforeEach(async () => {
    repository = new GameSnapshotRepository(db.prisma as unknown as PrismaService);
    const host = await createUser(db.prisma);
    const room = await createRoom(db.prisma, host.id);
    ({ id: matchId } = await createMatch(db.prisma, room.id));
  });

  it('creates a snapshot at version 0 and reads it back', async () => {
    await repository.create(matchId, { phase: 'call' });

    await expect(repository.findByMatch(matchId)).resolves.toMatchObject({
      version: 0,
      state: { phase: 'call' },
    });
  });

  it('keeps one snapshot per match', async () => {
    await repository.create(matchId, {});

    await expect(repository.create(matchId, {})).rejects.toMatchObject({ code: 'P2002' });
  });

  it('bumps the version on every save against the current version', async () => {
    await repository.create(matchId, { trick: 0 });

    await expect(repository.save(matchId, { trick: 1 }, 0)).resolves.toBe(1);
    await expect(repository.save(matchId, { trick: 2 }, 1)).resolves.toBe(2);
    await expect(repository.findByMatch(matchId)).resolves.toMatchObject({
      version: 2,
      state: { trick: 2 },
    });
  });

  it('detects a version conflict and keeps the winning write', async () => {
    await repository.create(matchId, { move: 'none' });
    // Two writers both read version 0; the first one to save wins.
    await repository.save(matchId, { move: 'human' }, 0);

    await expect(repository.save(matchId, { move: 'bot' }, 0)).rejects.toBeInstanceOf(
      SnapshotVersionConflictError,
    );
    await expect(repository.findByMatch(matchId)).resolves.toMatchObject({
      version: 1,
      state: { move: 'human' },
    });
  });

  it('lets exactly one of two concurrent writers win', async () => {
    await repository.create(matchId, {});

    const results = await Promise.allSettled([
      repository.save(matchId, { writer: 'a' }, 0),
      repository.save(matchId, { writer: 'b' }, 0),
    ]);

    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    const rejected = results.find((r) => r.status === 'rejected');
    expect(rejected?.reason).toBeInstanceOf(SnapshotVersionConflictError);
  });

  it('reports a conflict when the match has no snapshot', async () => {
    await expect(repository.save(matchId, {}, 0)).rejects.toBeInstanceOf(
      SnapshotVersionConflictError,
    );
  });
});
