import { HttpException, Logger, UseGuards } from '@nestjs/common';
import {
  ConnectedSocket,
  MessageBody,
  SubscribeMessage,
  WebSocketGateway,
  type OnGatewayConnection,
  type OnGatewayInit,
} from '@nestjs/websockets';

import {
  ErrorCode,
  ROOMS_NAMESPACE,
  RoomAddBotPayloadSchema,
  RoomClientEvent,
  RoomEmptyPayloadSchema,
  RoomInvitePayloadSchema,
  RoomInviteRespondPayloadSchema,
  RoomJoinPayloadSchema,
  RoomKickPayloadSchema,
  RoomReadyPayloadSchema,
  RoomRemoveBotPayloadSchema,
  RoomSetRulesPayloadSchema,
  RoomSitPayloadSchema,
  type LobbyState,
  type RoomAck,
} from '@lamma/shared';

import { WsAuthGuard } from '../auth/guards/ws-auth.guard';
import { socketAuth } from '../auth/ws/socket-auth';
import { gamesOfSocket } from '../game/supported-games';
import { LobbyLimiter } from './lobby.limiter';
import { RoomsEvents, userChannel } from './rooms.events';
import { RoomsService } from './rooms.service';

import type { Namespace, Socket } from 'socket.io';
import type { ZodType } from 'zod';

type AckError = Extract<RoomAck, { ok: false }>['error'];

/** The `{ code, message }` an HTTP-style error carries, or null for anything else. */
export function ackErrorOf(error: unknown): AckError | null {
  if (!(error instanceof HttpException)) {
    return null;
  }
  const body = error.getResponse();
  if (
    typeof body === 'object' &&
    'code' in body &&
    'message' in body &&
    typeof body.code === 'string' &&
    typeof body.message === 'string'
  ) {
    return { code: body.code, message: body.message };
  }
  return { code: ErrorCode.BAD_REQUEST, message: error.message };
}

/**
 * The lobby over Socket.IO (LAM-58), namespace `/rooms`. The handshake already checked the token
 * (LammaIoAdapter) and `WsAuthGuard` re-checks it on every event. Every payload is Zod-validated
 * and every event is answered with a {@link RoomAck}; failures never reach other players.
 *
 * Each player gets {@link LobbyLimiter}'s budget of valid events, checked before the service runs.
 *
 * Identity comes only from the token. Each connection joins its player's own channel on connect
 * (for invitations and kicks) and a room's channel only after `room:join` proves membership.
 */
@WebSocketGateway({ namespace: ROOMS_NAMESPACE })
@UseGuards(WsAuthGuard)
export class RoomsGateway implements OnGatewayInit<Namespace>, OnGatewayConnection<Socket> {
  private readonly logger = new Logger(RoomsGateway.name);

  constructor(
    private readonly rooms: RoomsService,
    private readonly events: RoomsEvents,
    private readonly limiter: LobbyLimiter,
  ) {}

  afterInit(server: Namespace): void {
    this.events.attach(server);
  }

  async handleConnection(socket: Socket): Promise<void> {
    const { userId } = socketAuth(socket);
    if (userId !== undefined) {
      await socket.join(userChannel(userId));
    }
  }

  /**
   * Subscribes this connection to a room the player sits in and returns its lobby. An app that can't
   * show the room's game is refused, so no `room:state` it can't read ever follows.
   */
  @SubscribeMessage(RoomClientEvent.JOIN)
  join(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomJoinPayloadSchema, payload, async (userId, { roomId }) => {
      const state = await this.rooms.get(userId, roomId, gamesOfSocket(socket));
      await this.events.subscribe(socket, roomId);
      return state;
    });
  }

  @SubscribeMessage(RoomClientEvent.INVITE)
  invite(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomInvitePayloadSchema, payload, async (userId, { userIds }) => {
      await this.rooms.invite(userId, userIds);
      return undefined;
    });
  }

  /** Accepting also subscribes this connection to the room. */
  @SubscribeMessage(RoomClientEvent.INVITE_RESPOND)
  respond(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomInviteRespondPayloadSchema, payload, async (userId, data) => {
      const state = await this.rooms.respondToInvite(
        userId,
        data.roomId,
        data.accept,
        gamesOfSocket(socket),
      );
      if (state !== null) {
        await this.events.subscribe(socket, state.id);
      }
      return state ?? undefined;
    });
  }

  @SubscribeMessage(RoomClientEvent.SIT)
  sit(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomSitPayloadSchema, payload, (userId, { seat }) =>
      this.rooms.sit(userId, seat),
    );
  }

  @SubscribeMessage(RoomClientEvent.ADD_BOT)
  addBot(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomAddBotPayloadSchema, payload, (userId, { seat, level }) =>
      this.rooms.addBot(userId, seat, level),
    );
  }

  @SubscribeMessage(RoomClientEvent.REMOVE_BOT)
  removeBot(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomRemoveBotPayloadSchema, payload, (userId, { seat }) =>
      this.rooms.removeBot(userId, seat),
    );
  }

  @SubscribeMessage(RoomClientEvent.KICK)
  kick(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomKickPayloadSchema, payload, (userId, data) =>
      this.rooms.kick(userId, data.userId),
    );
  }

  @SubscribeMessage(RoomClientEvent.READY)
  ready(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomReadyPayloadSchema, payload, (userId, { ready }) =>
      this.rooms.setReady(userId, ready),
    );
  }

  @SubscribeMessage(RoomClientEvent.LEAVE)
  leave(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomEmptyPayloadSchema, payload, async (userId) => {
      await this.rooms.leave(userId);
      return undefined;
    });
  }

  @SubscribeMessage(RoomClientEvent.START)
  start(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomEmptyPayloadSchema, payload, (userId) => this.rooms.start(userId));
  }

  @SubscribeMessage(RoomClientEvent.REMATCH)
  rematch(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomEmptyPayloadSchema, payload, (userId) =>
      this.rooms.rematch(userId),
    );
  }

  @SubscribeMessage(RoomClientEvent.SET_RULES)
  setRules(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<RoomAck> {
    return this.run(socket, RoomSetRulesPayloadSchema, payload, (userId, { ruleConfig }) =>
      this.rooms.setRules(userId, ruleConfig),
    );
  }

  /** Validates the payload, runs one lobby action as the socket's player and builds the ack. */
  private async run<T>(
    socket: Socket,
    schema: ZodType<T>,
    payload: unknown,
    work: (userId: string, data: T) => Promise<LobbyState | undefined>,
  ): Promise<RoomAck> {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      return { ok: false, error: { code: ErrorCode.UNAUTHORIZED, message: 'Sign in again' } };
    }
    const parsed = schema.safeParse(payload);
    if (!parsed.success) {
      const message = parsed.error.issues.map((issue) => issue.message).join('; ');
      return { ok: false, error: { code: ErrorCode.VALIDATION_ERROR, message } };
    }
    if (!this.limiter.tryAcquire(userId)) {
      return {
        ok: false,
        error: { code: ErrorCode.RATE_LIMITED, message: 'Too many lobby actions, slow down' },
      };
    }
    try {
      const state = await work(userId, parsed.data);
      return state === undefined ? { ok: true } : { ok: true, state };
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
