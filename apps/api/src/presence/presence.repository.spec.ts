import { RoomStatus } from '../generated/prisma/client';
import { PresenceRepository } from './presence.repository';

import type { PrismaService } from '../database/prisma.service';

const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const C = '33333333-3333-4333-8333-333333333333';

function setup() {
  const prisma = {
    friendship: { findMany: jest.fn().mockResolvedValue([]) },
    roomSeat: { findFirst: jest.fn().mockResolvedValue(null) },
  };
  return { prisma, repository: new PresenceRepository(prisma as unknown as PrismaService) };
}

describe('PresenceRepository', () => {
  it('lists the other side of every friendship of a player', async () => {
    const { prisma, repository } = setup();
    prisma.friendship.findMany.mockResolvedValue([
      { userAId: A, userBId: B },
      { userAId: C, userBId: A },
    ]);

    await expect(repository.friendIdsOf(A)).resolves.toEqual([B, C]);
    expect(prisma.friendship.findMany).toHaveBeenCalledWith({
      where: { OR: [{ userAId: A }, { userBId: A }] },
      select: { userAId: true, userBId: true },
    });
  });

  it.each([
    [null, null],
    [{ room: { status: RoomStatus.LOBBY } }, 'IN_ROOM'],
    [{ room: { status: RoomStatus.PLAYING } }, 'IN_MATCH'],
  ])('reads the activity of a seat %j as %s', async (seat, activity) => {
    const { prisma, repository } = setup();
    prisma.roomSeat.findFirst.mockResolvedValue(seat);

    await expect(repository.activityOf(A)).resolves.toBe(activity);
    expect(prisma.roomSeat.findFirst).toHaveBeenCalledWith({
      where: { userId: A, room: { status: { in: [RoomStatus.LOBBY, RoomStatus.PLAYING] } } },
      select: { room: { select: { status: true } } },
    });
  });
});
