import { Logger, UseGuards } from '@nestjs/common';
import {
  ConnectedSocket,
  MessageBody,
  SubscribeMessage,
  WebSocketGateway,
  type OnGatewayDisconnect,
  type OnGatewayInit,
} from '@nestjs/websockets';

import {
  MATCH_NAMESPACE,
  MatchActionPayloadSchema,
  MatchClientEvent,
  MatchErrorCode,
  MatchJoinPayloadSchema,
  type MatchAck,
} from '@lamma/shared';

import { WsAuthGuard } from '../auth/guards/ws-auth.guard';
import { socketAuth } from '../auth/ws/socket-auth';
import { gamesOfSocket } from '../game/supported-games';
import { MatchEvents } from './match.events';
import { MatchLimiter } from './match.limiter';
import { MatchService } from './match.service';

import type { Namespace, Socket } from 'socket.io';

/** The `clientSeq` of a payload that failed validation, if it has a readable one. */
export function clientSeqOf(payload: unknown): number | null {
  if (typeof payload === 'object' && payload !== null && 'clientSeq' in payload) {
    const { clientSeq } = payload;
    return typeof clientSeq === 'number' && Number.isInteger(clientSeq) ? clientSeq : null;
  }
  return null;
}

/**
 * A live match over Socket.IO (LAM-59), namespace `/match`. The handshake checked the token
 * (LammaIoAdapter) and `WsAuthGuard` re-checks it on every event; every payload is Zod-validated.
 * The seat always comes from the token's player, never from the payload, and each player may send
 * at most 5 moves a second (Standards §10).
 */
@WebSocketGateway({ namespace: MATCH_NAMESPACE })
@UseGuards(WsAuthGuard)
export class MatchGateway implements OnGatewayInit<Namespace>, OnGatewayDisconnect<Socket> {
  private readonly logger = new Logger(MatchGateway.name);

  constructor(
    private readonly matches: MatchService,
    private readonly events: MatchEvents,
    private readonly limiter: MatchLimiter,
  ) {}

  afterInit(server: Namespace): void {
    this.events.attach(server);
  }

  handleDisconnect(socket: Socket): void {
    this.matches.disconnected(socket.id);
  }

  /** Joins (or re-joins after a drop) a match the player sits at; its view follows. */
  @SubscribeMessage(MatchClientEvent.JOIN)
  async join(
    @ConnectedSocket() socket: Socket,
    @MessageBody() payload: unknown,
  ): Promise<MatchAck> {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      return { ok: false, error: { code: MatchErrorCode.UNAUTHORIZED, message: 'Sign in again' } };
    }
    const parsed = MatchJoinPayloadSchema.safeParse(payload);
    if (!parsed.success) {
      return {
        ok: false,
        error: {
          code: MatchErrorCode.VALIDATION_ERROR,
          message: parsed.error.issues[0]?.message ?? 'Invalid',
        },
      };
    }
    try {
      return await this.matches.join(socket, userId, parsed.data.matchId, gamesOfSocket(socket));
    } catch (error) {
      this.logger.error(error);
      return {
        ok: false,
        error: { code: MatchErrorCode.INTERNAL_ERROR, message: 'Something went wrong' },
      };
    }
  }

  /** A move. Nothing comes back when it is played (the views and events say so); a refusal does. */
  @SubscribeMessage(MatchClientEvent.ACTION)
  async action(@ConnectedSocket() socket: Socket, @MessageBody() payload: unknown): Promise<void> {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      this.events.error(socket, {
        clientSeq: clientSeqOf(payload),
        code: MatchErrorCode.UNAUTHORIZED,
        message: 'Sign in again',
      });
      return;
    }
    if (!this.limiter.tryAcquire(userId)) {
      this.events.error(socket, {
        clientSeq: clientSeqOf(payload),
        code: MatchErrorCode.RATE_LIMITED,
        message: 'Too many moves, slow down',
      });
      return;
    }
    const parsed = MatchActionPayloadSchema.safeParse(payload);
    if (!parsed.success) {
      this.events.error(socket, {
        clientSeq: clientSeqOf(payload),
        code: MatchErrorCode.VALIDATION_ERROR,
        message: parsed.error.issues.map((issue) => issue.message).join('; '),
      });
      return;
    }
    try {
      const refusal = await this.matches.act(userId, parsed.data);
      if (refusal !== null) this.events.error(socket, refusal);
    } catch (error) {
      this.logger.error(error);
      this.events.error(socket, {
        clientSeq: parsed.data.clientSeq,
        code: MatchErrorCode.INTERNAL_ERROR,
        message: 'Something went wrong',
      });
    }
  }
}
