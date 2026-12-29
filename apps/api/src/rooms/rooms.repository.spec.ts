import { Prisma, RoomStatus } from '../generated/prisma/client';
import { RoomsRepository, RoomsTx } from './rooms.repository';

import type { PrismaService } from '../database/prisma.service';

const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const R = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const pub = (id: string, username: string | null = 'nour') => ({
  id,
  username,
  displayName: 'x',
  avatarUrl: null,
});

function client() {
  return {
    room: {
      findUnique: jest.fn().mockResolvedValue(null),
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn().mockResolvedValue({ id: R }),
      update: jest.fn(),
      findMany: jest.fn().mockResolvedValue([]),
    },
    roomSeat: {
      findFirst: jest.fn().mockResolvedValue(null),
      update: jest.fn(),
      updateMany: jest.fn(),
    },
    roomInvite: {
      upsert: jest.fn(),
      count: jest.fn().mockResolvedValue(0),
      deleteMany: jest.fn(),
      findMany: jest.fn().mockResolvedValue([]),
    },
    match: {
      create: jest.fn().mockResolvedValue({ id: 'm1' }),
      count: jest.fn().mockResolvedValue(0),
    },
    $executeRaw: jest.fn().mockResolvedValue(1),
    $transaction: jest.fn(),
  };
}

function setup() {
  const prisma = client();
  prisma.$transaction.mockImplementation((work: (tx: unknown) => Promise<unknown>) => work(prisma));
  const tx = new RoomsTx(prisma as never);
  const repository = new RoomsRepository(prisma as unknown as PrismaService);
  return { prisma, tx, repository };
}

const storedRoom = {
  id: R,
  code: 'ABCDEF',
  hostId: A,
  status: RoomStatus.LOBBY,
  gameType: 'ESTIMATION',
  ruleConfig: {},
  rematchUntil: null,
  seats: [
    { seat: 0, userId: A, isBot: false, botLevel: null, ready: true, user: pub(A) },
    { seat: 1, userId: null, isBot: true, botLevel: 'EASY', ready: true, user: null },
  ],
};

describe('RoomsTx', () => {
  it('takes separate advisory locks for rooms and players', async () => {
    const { prisma, tx } = setup();

    await tx.lockRoom(R);
    await tx.lockPlayer(A);

    const keys = prisma.$executeRaw.mock.calls.map((call: unknown[]) => call[1]);
    expect(keys).toEqual([`rooms:${R}`, `room-player:${A}`]);
  });

  it('reads a room with its seats in order and public profiles', async () => {
    const { prisma, tx } = setup();
    prisma.room.findUnique.mockResolvedValueOnce(storedRoom).mockResolvedValueOnce(null);

    await expect(tx.findRoom(R)).resolves.toEqual(storedRoom);
    await expect(tx.findRoom(R)).resolves.toBeNull();
  });

  it('finds a room by code and the open room a player sits in', async () => {
    const { prisma, tx } = setup();
    prisma.room.findUnique.mockResolvedValueOnce({ id: R }).mockResolvedValueOnce(null);
    prisma.roomSeat.findFirst.mockResolvedValueOnce({ roomId: R }).mockResolvedValueOnce(null);

    await expect(tx.findRoomIdByCode('ABCDEF')).resolves.toBe(R);
    await expect(tx.findRoomIdByCode('ZZZZZZ')).resolves.toBeNull();
    await expect(tx.openRoomIdOf(A)).resolves.toBe(R);
    await expect(tx.openRoomIdOf(A)).resolves.toBeNull();
    expect(prisma.roomSeat.findFirst).toHaveBeenCalledWith({
      where: { userId: A, room: { status: { in: [RoomStatus.LOBBY, RoomStatus.PLAYING] } } },
      select: { roomId: true },
    });
  });

  it('creates a room with the host ready in seat 0 and three empty seats', async () => {
    const { prisma, tx } = setup();
    prisma.room.count.mockResolvedValueOnce(1);

    await expect(tx.codeExists('ABCDEF')).resolves.toBe(true);
    await expect(tx.createRoom(A, 'ABCDEF', 'ESTIMATION', { rounds: 18 })).resolves.toBe(R);

    const [args] = prisma.room.create.mock.calls[0] as [{ data: { seats: { create: object[] } } }];
    expect(args.data).toMatchObject({ gameType: 'ESTIMATION', ruleConfig: { rounds: 18 } });
    expect(args.data.seats.create).toEqual([
      { seat: 0, userId: A, isBot: false, botLevel: null, ready: true },
      { seat: 1, userId: null, isBot: false, botLevel: null, ready: false },
      { seat: 2, userId: null, isBot: false, botLevel: null, ready: false },
      { seat: 3, userId: null, isBot: false, botLevel: null, ready: false },
    ]);
  });

  it('writes seat occupants the way the seat CHECK constraint allows', async () => {
    const { prisma, tx } = setup();

    await tx.setSeat(R, 2, { kind: 'BOT', level: 'NORMAL' });
    await tx.moveSeat(R, 1, 3, B, true);

    const data = prisma.roomSeat.update.mock.calls.map(
      (call: unknown[]) => (call[0] as { data: object }).data,
    );
    expect(data).toEqual([
      { userId: null, isBot: true, botLevel: 'NORMAL', ready: true },
      { userId: null, isBot: false, botLevel: null, ready: false },
      { userId: B, isBot: false, botLevel: null, ready: true },
    ]);
  });

  it('updates host and status, and opens a match', async () => {
    const { prisma, tx } = setup();

    await tx.setHost(R, B);
    await tx.setStatus(R, RoomStatus.PLAYING);
    const players = [
      { seat: 0, userId: A, botLevel: null },
      { seat: 1, userId: null, botLevel: 'EASY' as const },
    ];
    await expect(tx.createMatch(R, 'ESTIMATION', players)).resolves.toBe('m1');

    expect(prisma.room.update).toHaveBeenCalledWith({ where: { id: R }, data: { hostId: B } });
    expect(prisma.room.update).toHaveBeenCalledWith({
      where: { id: R },
      data: { status: RoomStatus.PLAYING },
    });
    expect(prisma.match.create).toHaveBeenCalledWith({
      data: { roomId: R, gameType: 'ESTIMATION', players: { create: players } },
      select: { id: true },
    });
  });

  it('knows a finished match and opens and closes the rematch window', async () => {
    const { prisma, tx } = setup();
    prisma.match.count.mockResolvedValueOnce(1);
    const until = new Date('2026-12-18T17:00:30.000Z');

    await expect(tx.hasFinishedMatch(R)).resolves.toBe(true);
    await expect(tx.hasFinishedMatch(R)).resolves.toBe(false);
    await tx.setRematchUntil(R, until);
    await tx.setRematchUntil(R, null);
    await tx.setRules(R, { rounds: 9 });
    await tx.clearReady(R, 'host-1');

    expect(prisma.match.count).toHaveBeenCalledWith({
      where: { roomId: R, endedAt: { not: null }, finalScores: { not: Prisma.DbNull } },
    });
    expect(prisma.room.update).toHaveBeenCalledWith({
      where: { id: R },
      data: { rematchUntil: until },
    });
    expect(prisma.room.update).toHaveBeenCalledWith({
      where: { id: R },
      data: { rematchUntil: null },
    });
    expect(prisma.room.update).toHaveBeenCalledWith({
      where: { id: R },
      data: { ruleConfig: { rounds: 9 } },
    });
    expect(prisma.roomSeat.updateMany).toHaveBeenCalledWith({
      where: { roomId: R, ready: true, NOT: { userId: 'host-1' } },
      data: { ready: false },
    });
  });

  it('records, checks and drops invitations', async () => {
    const { prisma, tx } = setup();
    prisma.roomInvite.count.mockResolvedValueOnce(1);

    const at = await tx.upsertInvite(R, A, B);
    await expect(tx.hasInvite(R, B)).resolves.toBe(true);
    await tx.deleteInvite(R, B);
    await tx.deleteInvites(R);

    expect(prisma.roomInvite.upsert).toHaveBeenCalledWith({
      where: { roomId_toId: { roomId: R, toId: B } },
      create: { roomId: R, fromId: A, toId: B, createdAt: at },
      update: { fromId: A, createdAt: at },
    });
    expect(prisma.roomInvite.deleteMany).toHaveBeenCalledWith({ where: { roomId: R, toId: B } });
    expect(prisma.roomInvite.deleteMany).toHaveBeenCalledWith({ where: { roomId: R } });
  });
});

describe('RoomsRepository', () => {
  it('lists lobbies waiting on a rematch', async () => {
    const { prisma, repository } = setup();
    const until = new Date('2026-12-18T17:00:30.000Z');
    prisma.room.findMany.mockResolvedValueOnce([
      { id: R, rematchUntil: until },
      { id: 'raced', rematchUntil: null },
    ]);

    await expect(repository.rematchWindows()).resolves.toEqual([{ id: R, rematchUntil: until }]);
    expect(prisma.room.findMany).toHaveBeenCalledWith({
      where: { status: RoomStatus.LOBBY, rematchUntil: { not: null } },
      select: { id: true, rematchUntil: true },
    });
  });

  it('runs work in one transaction', async () => {
    const { prisma, repository } = setup();

    await expect(repository.transaction((tx) => tx.codeExists('X'))).resolves.toBe(false);
    expect(prisma.$transaction).toHaveBeenCalledTimes(1);
  });

  it('reads a room outside a transaction', async () => {
    const { prisma, repository } = setup();
    prisma.room.findUnique.mockResolvedValueOnce(storedRoom).mockResolvedValueOnce(null);

    await expect(repository.findRoom(R)).resolves.toEqual(storedRoom);
    await expect(repository.findRoom(R)).resolves.toBeNull();
  });

  it('lists invitations to open lobbies, newest first', async () => {
    const { prisma, repository } = setup();
    const at = new Date();
    prisma.roomInvite.findMany.mockResolvedValue([
      { roomId: R, createdAt: at, room: { gameType: 'ESTIMATION' }, from: pub(A) },
    ]);

    await expect(repository.listInvitesFor(B)).resolves.toEqual([
      { roomId: R, gameType: 'ESTIMATION', createdAt: at, from: pub(A) },
    ]);
    expect(prisma.roomInvite.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { toId: B, room: { status: RoomStatus.LOBBY } } }),
    );
  });
});
