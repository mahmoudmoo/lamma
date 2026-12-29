import { rulesSchemaFor, type LobbySeat, type LobbyState } from '@lamma/shared';

import type { RoomRecord, SeatRecord } from './rooms.repository';

export function isEmptySeat(seat: SeatRecord): boolean {
  return !seat.isBot && seat.userId === null;
}

function toLobbySeat(seat: SeatRecord): LobbySeat {
  if (seat.isBot && seat.botLevel !== null) {
    return { seat: seat.seat, kind: 'BOT', level: seat.botLevel };
  }
  if (seat.user !== null) {
    return { seat: seat.seat, kind: 'HUMAN', user: seat.user, ready: seat.ready };
  }
  return { seat: seat.seat, kind: 'EMPTY' };
}

/** The view every member of a room gets (the lobby hides nothing). */
export function toLobbyState(room: RoomRecord): LobbyState {
  return {
    id: room.id,
    code: room.code,
    status: room.status,
    hostId: room.hostId,
    gameType: room.gameType,
    seats: room.seats.map(toLobbySeat),
    rules: rulesSchemaFor(room.gameType).parse(room.ruleConfig),
    rematchUntil: room.rematchUntil?.toISOString() ?? null,
    // The rules were just read as the rules of this very game.
  } as LobbyState;
}
