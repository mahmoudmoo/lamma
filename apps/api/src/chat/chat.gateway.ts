import { Logger, UseGuards } from '@nestjs/common';
import {
  ConnectedSocket,
  MessageBody,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';

import {
  ChatClientEvent,
  ChatHistoryPayloadSchema,
  ChatSendPayloadSchema,
  ChatServerEvent,
  ErrorCode,
  ROOMS_NAMESPACE,
  StickerClientEvent,
  StickerSendPayloadSchema,
  StickerServerEvent,
  type ChatHistoryAck,
  type ChatSendAck,
  type StickerSendAck,
  type StickerShown,
} from '@lamma/shared';

import { WsAuthGuard } from '../auth/guards/ws-auth.guard';
import { socketAuth } from '../auth/ws/socket-auth';
import { roomChannel } from '../rooms/rooms.events';
import { ackErrorOf } from '../rooms/rooms.gateway';
import { ChatService } from './chat.service';

import type { Namespace, Socket } from 'socket.io';
import type { ZodType } from 'zod';

interface AckFailure {
  ok: false;
  error: { code: string; message: string };
}

/**
 * Room chat over the `/rooms` namespace (LAM-63). A message goes to the room's channel, which only
 * sockets that passed the member check in `room:join` are in, and leaves with whoever is kicked,
 * replaced or leaves. Identity comes only from the token; every payload is Zod-validated.
 */
@WebSocketGateway({ namespace: ROOMS_NAMESPACE })
@UseGuards(WsAuthGuard)
export class ChatGateway {
  private readonly logger = new Logger(ChatGateway.name);

  @WebSocketServer()
  private readonly server!: Namespace;

  constructor(private readonly chat: ChatService) {}

  @SubscribeMessage(ChatClientEvent.SEND)
  send(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<ChatSendAck> {
    return this.run(socket, ChatSendPayloadSchema, payload, async (userId, { roomId, body }) => {
      const message = await this.chat.send(userId, roomId, body);
      this.server.to(roomChannel(roomId)).emit(ChatServerEvent.MESSAGE, message);
      return { ok: true, message };
    });
  }

  /** LAM-65: a sticker at the table, stored in the chat and shown over the sender's seat. */
  @SubscribeMessage(StickerClientEvent.SEND)
  sendSticker(
    @ConnectedSocket() socket: Socket,
    @MessageBody() payload: unknown,
  ): Promise<StickerSendAck> {
    return this.run(socket, StickerSendPayloadSchema, payload, async (userId, data) => {
      const message = await this.chat.sendSticker(userId, data.roomId, data.stickerId);
      const channel = this.server.to(roomChannel(data.roomId));
      channel.emit(ChatServerEvent.MESSAGE, message);
      channel.emit(StickerServerEvent.SHOWN, {
        roomId: message.roomId,
        userId,
        stickerId: data.stickerId,
        key: message.sticker?.key ?? null,
        url: message.sticker?.url ?? null,
      } satisfies StickerShown);
      return { ok: true, message };
    });
  }

  @SubscribeMessage(ChatClientEvent.HISTORY)
  history(
    @ConnectedSocket() socket: Socket,
    @MessageBody() payload: unknown,
  ): Promise<ChatHistoryAck> {
    return this.run(socket, ChatHistoryPayloadSchema, payload, async (userId, data) => ({
      ok: true,
      ...(await this.chat.history(userId, data.roomId, data.before)),
    }));
  }

  private async run<T, A>(
    socket: Socket,
    schema: ZodType<T>,
    payload: unknown,
    work: (userId: string, data: T) => Promise<A>,
  ): Promise<A | AckFailure> {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      return { ok: false, error: { code: ErrorCode.UNAUTHORIZED, message: 'Sign in again' } };
    }
    const parsed = schema.safeParse(payload);
    if (!parsed.success) {
      const message = parsed.error.issues.map((issue) => issue.message).join('; ');
      return { ok: false, error: { code: ErrorCode.VALIDATION_ERROR, message } };
    }
    try {
      return await work(userId, parsed.data);
    } catch (error) {
      const known = ackErrorOf(error);
      if (known !== null) {
        return { ok: false, error: known };
      }
      this.logger.error(error);
      return {
        ok: false,
        error: { code: ErrorCode.INTERNAL_ERROR, message: 'Something went wrong' },
      };
    }
  }
}
