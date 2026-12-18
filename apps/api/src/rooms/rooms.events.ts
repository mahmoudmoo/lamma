import { Injectable } from '@nestjs/common';

import { RoomServerEvent, type LobbyState, type RoomInvite } from '@lamma/shared';

import { VoiceService } from '../voice/voice.service';

import type { Namespace, Socket } from 'socket.io';

/** Socket.IO room that every member of a lobby subscribes to (`room:join`). */
export function roomChannel(roomId: string): string {
  return `room:${roomId}`;
}

/** Socket.IO room that holds every connection of one player, joined on connect. */
export function userChannel(userId: string): string {
  return `user:${userId}`;
}

/**
 * Sends lobby events. REST routes and gateway handlers both change rooms, so the service emits
 * through this one place once the `/rooms` gateway has handed over its namespace. Events only go
 * to channels: a room's channel holds only sockets that passed the member check in `room:join`,
 * and a player's channel only that player's own sockets.
 *
 * A player who loses their seat (leaves, is kicked or is replaced) also leaves the room's voice
 * call (LAM-64), so a token they still hold stops being any use.
 */
@Injectable()
export class RoomsEvents {
  private server: Namespace | null = null;

  constructor(private readonly voice: VoiceService) {}

  attach(server: Namespace): void {
    this.server = server;
  }

  subscribe(socket: Socket, roomId: string): Promise<void> | void {
    return socket.join(roomChannel(roomId));
  }

  state(state: LobbyState): void {
    this.server?.to(roomChannel(state.id)).emit(RoomServerEvent.STATE, state);
  }

  invite(toUserId: string, invite: RoomInvite): void {
    this.server?.to(userChannel(toUserId)).emit(RoomServerEvent.INVITE_RECEIVED, invite);
  }

  /** Stops a player's sockets from hearing a room they are no longer in. */
  detach(userId: string, roomId: string): void {
    this.server?.in(userChannel(userId)).socketsLeave(roomChannel(roomId));
    this.voice.drop(userId, roomId);
  }

  kicked(userId: string, roomId: string): void {
    this.detach(userId, roomId);
    this.server?.to(userChannel(userId)).emit(RoomServerEvent.KICKED, { roomId });
  }

  /** A player whose seat went to a bot when the rematch started without them. */
  replaced(userId: string, roomId: string): void {
    this.detach(userId, roomId);
    this.server?.to(userChannel(userId)).emit(RoomServerEvent.REPLACED, { roomId });
  }

  closed(roomId: string): void {
    this.server?.to(roomChannel(roomId)).emit(RoomServerEvent.CLOSED, { roomId });
    this.server?.in(roomChannel(roomId)).socketsLeave(roomChannel(roomId));
  }

  matchStarting(roomId: string, matchId: string): void {
    this.server?.to(roomChannel(roomId)).emit(RoomServerEvent.MATCH_STARTING, { roomId, matchId });
  }
}
