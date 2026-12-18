import { Injectable } from '@nestjs/common';

import { PresenceStatus } from '@lamma/shared';

import { PrismaService } from '../database/prisma.service';
import { RoomStatus } from '../generated/prisma/client';

/** What a connected player is doing, when it is more than being online. */
export type Activity = typeof PresenceStatus.IN_ROOM | typeof PresenceStatus.IN_MATCH;

/** The two reads presence needs. Read-only: rooms and friendships are owned by their modules. */
@Injectable()
export class PresenceRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** Ids of everyone who is friends with `userId`. */
  async friendIdsOf(userId: string): Promise<string[]> {
    const rows = await this.prisma.friendship.findMany({
      where: { OR: [{ userAId: userId }, { userBId: userId }] },
      select: { userAId: true, userBId: true },
    });
    return rows.map((row) => (row.userAId === userId ? row.userBId : row.userAId));
  }

  /** IN_ROOM while the player sits in a lobby, IN_MATCH during a match, otherwise null. */
  async activityOf(userId: string): Promise<Activity | null> {
    const seat = await this.prisma.roomSeat.findFirst({
      where: { userId, room: { status: { in: [RoomStatus.LOBBY, RoomStatus.PLAYING] } } },
      select: { room: { select: { status: true } } },
    });
    if (seat === null) {
      return null;
    }
    return seat.room.status === RoomStatus.PLAYING
      ? PresenceStatus.IN_MATCH
      : PresenceStatus.IN_ROOM;
  }
}
