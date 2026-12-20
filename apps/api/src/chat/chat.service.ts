import { HttpException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';

import { CHAT_HISTORY_PAGE_SIZE, ErrorCode, type ChatMessage } from '@lamma/shared';

import { StickerSendLimiter } from '../stickers/sticker-send.limiter';
import { StickersService } from '../stickers/stickers.service';
import { ChatLimiter } from './chat.limiter';
import { ChatRepository, type ChatRecord } from './chat.repository';

function toMessage(record: ChatRecord): ChatMessage {
  return {
    ...record,
    // A text body is never empty, so an empty one was a sticker, maybe deleted since.
    stickerSent: record.sticker !== null || record.body === '',
    createdAt: record.createdAt.toISOString(),
  };
}

/** The same answer as for a missing room, so a stranger can't tell which rooms exist. */
function roomNotFound(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Room not found' });
}

/**
 * Room chat (LAM-63). Only players seated in an open room can write or read it. Bodies are stored
 * as plain text; the app shows them as text and never opens a link by itself.
 */
@Injectable()
export class ChatService {
  constructor(
    private readonly chat: ChatRepository,
    private readonly limiter: ChatLimiter,
    private readonly stickers: StickersService,
    private readonly stickerLimiter: StickerSendLimiter,
  ) {}

  /**
   * Stores one message. The budget is checked before the database, so a flood costs no queries.
   *
   * @throws HttpException 429 `RATE_LIMITED` past 10 messages in 10 s.
   * @throws NotFoundException when the player doesn't sit in the open room.
   */
  /**
   * Sends a sticker the player can see (built-in, theirs or a friend's) as a chat message.
   *
   * @throws HttpException 429 `RATE_LIMITED` past 5 stickers in 10 s.
   * @throws NotFoundException when the player doesn't sit in the open room, or can't see the
   *   sticker.
   */
  async sendSticker(userId: string, roomId: string, stickerId: string): Promise<ChatMessage> {
    if (!this.stickerLimiter.tryAcquire(userId)) {
      throw new HttpException(
        { code: ErrorCode.RATE_LIMITED, message: 'Too many stickers, wait a few seconds' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    await this.requireMember(roomId, userId);
    if ((await this.stickers.visible(userId, stickerId)) === null) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Sticker not found' });
    }
    return toMessage(await this.chat.createSticker(roomId, userId, stickerId));
  }

  async send(userId: string, roomId: string, body: string): Promise<ChatMessage> {
    if (!this.limiter.tryAcquire(userId)) {
      throw new HttpException(
        { code: ErrorCode.RATE_LIMITED, message: 'Too many messages, wait a few seconds' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    await this.requireMember(roomId, userId);
    return toMessage(await this.chat.create(roomId, userId, body));
  }

  /**
   * The {@link CHAT_HISTORY_PAGE_SIZE} messages before `before` (or the latest), oldest first.
   *
   * @throws NotFoundException when the player doesn't sit in the open room, or `before` isn't one
   *   of the room's messages.
   */
  async history(
    userId: string,
    roomId: string,
    before?: string,
  ): Promise<{ messages: ChatMessage[]; hasMore: boolean }> {
    await this.requireMember(roomId, userId);
    let cursor: { id: string; createdAt: Date } | undefined;
    if (before !== undefined) {
      const createdAt = await this.chat.createdAtOf(roomId, before);
      if (createdAt === null) {
        throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Message not found' });
      }
      cursor = { id: before, createdAt };
    }
    const rows = await this.chat.newest(roomId, CHAT_HISTORY_PAGE_SIZE + 1, cursor);
    const hasMore = rows.length > CHAT_HISTORY_PAGE_SIZE;
    const page = rows.slice(0, CHAT_HISTORY_PAGE_SIZE).reverse();
    return { messages: page.map(toMessage), hasMore };
  }

  private async requireMember(roomId: string, userId: string): Promise<void> {
    if (!(await this.chat.isMember(roomId, userId))) {
      throw roomNotFound();
    }
  }
}
