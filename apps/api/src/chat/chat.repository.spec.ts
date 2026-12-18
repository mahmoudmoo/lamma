import { ChatRepository } from './chat.repository';

import type { PrismaService } from '../database/prisma.service';

const ME = '11111111-1111-4111-8111-111111111111';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const MSG = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const AT = new Date('2026-12-18T18:00:00.000Z');
const SELECT = { id: true, roomId: true, userId: true, body: true, createdAt: true };

function setup() {
  const prisma = {
    roomSeat: { findFirst: jest.fn().mockResolvedValue(null) },
    chatMessage: {
      create: jest.fn().mockResolvedValue({ id: MSG }),
      findFirst: jest.fn().mockResolvedValue(null),
      findMany: jest.fn().mockResolvedValue([]),
    },
  };
  return { prisma, repository: new ChatRepository(prisma as unknown as PrismaService) };
}

describe('ChatRepository', () => {
  it('counts only a seat in an open room as membership', async () => {
    const { prisma, repository } = setup();
    prisma.roomSeat.findFirst.mockResolvedValueOnce({ id: 'seat' });

    await expect(repository.isMember(ROOM, ME)).resolves.toBe(true);
    await expect(repository.isMember(ROOM, ME)).resolves.toBe(false);
    expect(prisma.roomSeat.findFirst).toHaveBeenCalledWith({
      where: { roomId: ROOM, userId: ME, room: { status: { not: 'CLOSED' } } },
      select: { id: true },
    });
  });

  it('stores a message', async () => {
    const { prisma, repository } = setup();
    await expect(repository.create(ROOM, ME, 'hi')).resolves.toEqual({ id: MSG });
    expect(prisma.chatMessage.create).toHaveBeenCalledWith({
      data: { roomId: ROOM, userId: ME, body: 'hi' },
      select: SELECT,
    });
  });

  it("finds a cursor only among the room's own messages", async () => {
    const { prisma, repository } = setup();
    prisma.chatMessage.findFirst.mockResolvedValueOnce({ createdAt: AT });

    await expect(repository.createdAtOf(ROOM, MSG)).resolves.toEqual(AT);
    await expect(repository.createdAtOf(ROOM, MSG)).resolves.toBeNull();
    expect(prisma.chatMessage.findFirst).toHaveBeenCalledWith({
      where: { id: MSG, roomId: ROOM },
      select: { createdAt: true },
    });
  });

  it('pages newest first, breaking ties on createdAt by id', async () => {
    const { prisma, repository } = setup();
    await repository.newest(ROOM, 51);
    await repository.newest(ROOM, 51, { id: MSG, createdAt: AT });

    const order = [{ createdAt: 'desc' }, { id: 'desc' }];
    expect(prisma.chatMessage.findMany).toHaveBeenNthCalledWith(1, {
      where: { roomId: ROOM },
      orderBy: order,
      take: 51,
      select: SELECT,
    });
    expect(prisma.chatMessage.findMany).toHaveBeenNthCalledWith(2, {
      where: {
        roomId: ROOM,
        OR: [{ createdAt: { lt: AT } }, { createdAt: AT, id: { lt: MSG } }],
      },
      orderBy: order,
      take: 51,
      select: SELECT,
    });
  });
});
