import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';

@Injectable()
export class VoiceRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** Whether the player sits in the room and the room is still open (lobby or match). */
  async isMember(roomId: string, userId: string): Promise<boolean> {
    const seat = await this.prisma.roomSeat.findFirst({
      where: { roomId, userId, room: { status: { not: 'CLOSED' } } },
      select: { id: true },
    });
    return seat !== null;
  }
}
