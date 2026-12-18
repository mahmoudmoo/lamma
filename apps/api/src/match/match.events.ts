import { Injectable } from '@nestjs/common';

import {
  MatchServerEvent,
  type MatchErrorPayload,
  type MatchEventPayload,
  type MatchViewPayload,
} from '@lamma/shared';

import type { MatchOutbox } from './match-runtime';
import type { Namespace, Socket } from 'socket.io';

/** Socket.IO room of every player connection that joined a match. Public events go here. */
export function matchChannel(matchId: string): string {
  return `match:${matchId}`;
}

/** Socket.IO room of one player's connections to one match. Their hand only ever goes here. */
export function seatChannel(matchId: string, userId: string): string {
  return `match:${matchId}:user:${userId}`;
}

/**
 * Sends match events on the `/match` namespace. A socket joins a match's channels only after
 * `match:join` proved its player has a seat there, so a view (with a hand) reaches its own
 * player's connections and nobody else's.
 */
@Injectable()
export class MatchEvents implements MatchOutbox {
  private server: Namespace | null = null;

  attach(server: Namespace): void {
    this.server = server;
  }

  async subscribe(socket: Socket, matchId: string, userId: string): Promise<void> {
    await socket.join([matchChannel(matchId), seatChannel(matchId, userId)]);
  }

  /** The player left the table: their sockets stop hearing it. */
  detach(matchId: string, userId: string): void {
    const sockets = this.server?.in(seatChannel(matchId, userId));
    sockets?.socketsLeave([matchChannel(matchId), seatChannel(matchId, userId)]);
  }

  /** The match is over: nobody needs its channels any more. */
  close(matchId: string, userIds: readonly string[]): void {
    for (const userId of userIds) {
      this.server?.in(seatChannel(matchId, userId)).socketsLeave(seatChannel(matchId, userId));
    }
    this.server?.in(matchChannel(matchId)).socketsLeave(matchChannel(matchId));
  }

  view(matchId: string, userId: string, payload: MatchViewPayload): void {
    this.server?.to(seatChannel(matchId, userId)).emit(MatchServerEvent.VIEW, payload);
  }

  event(matchId: string, payload: MatchEventPayload): void {
    this.server?.to(matchChannel(matchId)).emit(MatchServerEvent.EVENT, payload);
  }

  error(socket: Socket, payload: MatchErrorPayload): void {
    socket.emit(MatchServerEvent.ERROR, payload);
  }
}
