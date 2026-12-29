import { SnapshotVersionConflictError } from '../game/game-snapshot.repository';
import { Prisma, RoomStatus } from '../generated/prisma/client';
import { MatchRepository } from './match.repository';

import type { PrismaService } from '../database/prisma.service';

const MATCH = '11111111-1111-4111-8111-111111111111';
const ROOM = '22222222-2222-4222-8222-222222222222';
const HOST = '33333333-3333-4333-8333-333333333333';

function setup() {
  const tx = {
    gameSnapshot: {
      create: jest.fn().mockResolvedValue({}),
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
    },
    round: { upsert: jest.fn(), update: jest.fn() },
    match: {
      update: jest.fn().mockResolvedValue({ roomId: ROOM, room: { hostId: HOST } }),
    },
    room: { update: jest.fn() },
    roomSeat: { updateMany: jest.fn() },
  };
  const prisma = {
    match: { findFirst: jest.fn(), findMany: jest.fn(), updateMany: jest.fn() },
    $transaction: jest.fn((work: (client: typeof tx) => Promise<unknown>) => work(tx)),
  };
  return { tx, prisma, repository: new MatchRepository(prisma as unknown as PrismaService) };
}

describe('MatchRepository', () => {
  it('finds a live match with its room table and snapshot', async () => {
    const { prisma, repository } = setup();
    prisma.match.findFirst.mockResolvedValueOnce(null);
    await expect(repository.findLive(MATCH)).resolves.toBeNull();

    prisma.match.findFirst.mockResolvedValueOnce({
      id: MATCH,
      roomId: ROOM,
      gameType: 'ESTIMATION',
      room: { hostId: HOST, ruleConfig: { rounds: 1 }, seats: [] },
      snapshot: { state: {}, version: 2 },
    });
    await expect(repository.findLive(MATCH)).resolves.toEqual({
      id: MATCH,
      roomId: ROOM,
      hostId: HOST,
      gameType: 'ESTIMATION',
      ruleConfig: { rounds: 1 },
      seats: [],
      snapshot: { state: {}, version: 2 },
    });
    expect(prisma.match.findFirst).toHaveBeenLastCalledWith(
      expect.objectContaining({
        where: { id: MATCH, endedAt: null, room: { status: RoomStatus.PLAYING } },
      }),
    );
  });

  it('lists the matches a restart picks up', async () => {
    const { prisma, repository } = setup();
    prisma.match.findMany.mockResolvedValue([{ id: MATCH }]);
    await expect(repository.liveMatchIds()).resolves.toEqual([MATCH]);
    expect(prisma.match.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { endedAt: null, room: { status: RoomStatus.PLAYING }, snapshot: { isNot: null } },
      }),
    );
  });

  it('saves the first deal with its round row', async () => {
    const { tx, repository } = setup();
    await expect(
      repository.begin(MATCH, { a: 1 }, [{ kind: 'start', number: 1, dealer: 2, commitment: 'c' }]),
    ).resolves.toBe(0);
    expect(tx.gameSnapshot.create).toHaveBeenCalledWith({
      data: { matchId: MATCH, state: { a: 1 } },
    });
    expect(tx.round.upsert).toHaveBeenCalledWith({
      where: { matchId_number: { matchId: MATCH, number: 1 } },
      create: { matchId: MATCH, number: 1, dealer: 2, commitment: 'c' },
      update: expect.objectContaining({
        dealer: 2,
        commitment: 'c',
        revealedDeck: Prisma.DbNull,
        revealedSalt: null,
      }) as unknown,
    });
  });

  it('saves a move against its version, with its reveal and scores', async () => {
    const { tx, repository } = setup();
    await expect(
      repository.persist(MATCH, { b: 2 }, 4, [
        { kind: 'reveal', number: 1, deckOrder: [3, 1], salt: 's' },
        { kind: 'score', number: 1, call: { c: 1 }, estimates: [1], tricks: [2], scores: [3] },
      ]),
    ).resolves.toBe(5);
    expect(tx.gameSnapshot.updateMany).toHaveBeenCalledWith({
      where: { matchId: MATCH, version: 4 },
      data: { state: { b: 2 }, version: { increment: 1 } },
    });
    expect(tx.round.update).toHaveBeenCalledWith({
      where: { matchId_number: { matchId: MATCH, number: 1 } },
      data: { revealedDeck: [3, 1], revealedSalt: 's' },
    });
    expect(tx.round.update).toHaveBeenCalledWith({
      where: { matchId_number: { matchId: MATCH, number: 1 } },
      data: { call: { c: 1 }, estimates: [1], tricks: [2], scores: [3] },
    });
  });

  it('leaves empty what a game does not have: no call, estimates or tricks', async () => {
    const { tx, repository } = setup();
    await repository.persist(MATCH, {}, 0, [{ kind: 'score', number: 2, scores: [8, 0] }]);
    expect(tx.round.update).toHaveBeenCalledWith({
      where: { matchId_number: { matchId: MATCH, number: 2 } },
      data: {
        call: Prisma.DbNull,
        estimates: Prisma.DbNull,
        tricks: Prisma.DbNull,
        scores: [8, 0],
      },
    });
  });

  it('refuses a stale version', async () => {
    const { tx, repository } = setup();
    tx.gameSnapshot.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(repository.persist(MATCH, {}, 1, [])).rejects.toBeInstanceOf(
      SnapshotVersionConflictError,
    );
    expect(tx.round.update).not.toHaveBeenCalled();
  });

  it('ends a match and sends its room back to the lobby, host ready', async () => {
    const { tx, repository } = setup();
    await repository.finish(MATCH, { totals: [1, 2, 3, 4] });

    expect(tx.match.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: MATCH },
        data: { endedAt: expect.any(Date) as Date, finalScores: { totals: [1, 2, 3, 4] } },
      }),
    );
    expect(tx.room.update).toHaveBeenCalledWith({
      where: { id: ROOM },
      data: { status: RoomStatus.LOBBY },
    });
    expect(tx.roomSeat.updateMany).toHaveBeenNthCalledWith(1, {
      where: { roomId: ROOM, userId: { not: null } },
      data: { ready: false },
    });
    expect(tx.roomSeat.updateMany).toHaveBeenNthCalledWith(2, {
      where: { roomId: ROOM, userId: HOST },
      data: { ready: true },
    });
  });

  it('abandons an unfinished match', async () => {
    const { prisma, repository } = setup();
    await repository.abandon(MATCH);
    expect(prisma.match.updateMany).toHaveBeenCalledWith({
      where: { id: MATCH, endedAt: null },
      data: { endedAt: expect.any(Date) as Date },
    });
  });
});
