import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';

/** A stored chat line as the gateway sends it. */
export interface ChatRecord {
  id: string;
  roomId: string;
  userId: string;
  body: string;
  sticker: { id: string; key: string | null; url: string | null; animated: boolean } | null;
  createdAt: Date;
}

const CHAT_SELECT = {
  id: true,
  roomId: true,
  userId: true,
  body: true,
  sticker: { select: { id: true, key: true, url: true, animated: true } },
  createdAt: true,
} as const;

@Injectable()
export class ChatRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** Whether the player sits in the room and the room is still open (lobby or match). */
  async isMember(roomId: string, userId: string): Promise<boolean> {
    const seat = await this.prisma.roomSeat.findFirst({
      where: { roomId, userId, room: { status: { not: 'CLOSED' } } },
      select: { id: true },
    });
    return seat !== null;
  }

  create(roomId: string, userId: string, body: string): Promise<ChatRecord> {
    return this.prisma.chatMessage.create({ data: { roomId, userId, body }, select: CHAT_SELECT });
  }

  /** A sticker message (LAM-65): empty body, the sticker attached. */
  createSticker(roomId: string, userId: string, stickerId: string): Promise<ChatRecord> {
    return this.prisma.chatMessage.create({
      data: { roomId, userId, body: '', stickerId },
      select: CHAT_SELECT,
    });
  }

  /** When the room's message `id` was written, or null when the room has no such message. */
  async createdAtOf(roomId: string, id: string): Promise<Date | null> {
    const message = await this.prisma.chatMessage.findFirst({
      where: { id, roomId },
      select: { createdAt: true },
    });
    return message?.createdAt ?? null;
  }

  /**
   * Up to `take` of the room's messages, newest first, older than the cursor when there is one.
   * Ties on `createdAt` are broken by id, so a page never skips or repeats a message.
   */
  newest(
    roomId: string,
    take: number,
    before?: { id: string; createdAt: Date },
  ): Promise<ChatRecord[]> {
    return this.prisma.chatMessage.findMany({
      where: {
        roomId,
        ...(before === undefined
          ? {}
          : {
              OR: [
                { createdAt: { lt: before.createdAt } },
                { createdAt: before.createdAt, id: { lt: before.id } },
              ],
            }),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take,
      select: CHAT_SELECT,
    });
  }
}
