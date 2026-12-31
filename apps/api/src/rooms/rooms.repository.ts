import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';
import {
  PUBLIC_USER_SELECT,
  toPublicUser,
  type PublicUserRecord,
} from '../friends/friends.repository';
import { Prisma, RoomStatus, type BotLevel, type GameType } from '../generated/prisma/client';

/** One of a room's four seats as stored: empty, a player or a bot. */
export interface SeatRecord {
  seat: number;
  userId: string | null;
  isBot: boolean;
  botLevel: BotLevel | null;
  ready: boolean;
  user: PublicUserRecord | null;
}

export interface RoomRecord {
  id: string;
  code: string;
  hostId: string;
  status: RoomStatus;
  gameType: GameType;
  ruleConfig: unknown;
  /** Set while a rematch waits on the players (LAM-62). */
  rematchUntil: Date | null;
  seats: SeatRecord[];
}

/** Who plays a seat of a new match: a player or a bot. */
export type MatchSeatPlayer =
  | { seat: number; userId: string; botLevel: null }
  | { seat: number; userId: null; botLevel: BotLevel };

export interface InviteRecord {
  roomId: string;
  gameType: GameType;
  from: PublicUserRecord;
  createdAt: Date;
}

/** What a seat holds after a change. */
export type SeatOccupant =
  | { kind: 'EMPTY' }
  | { kind: 'HUMAN'; userId: string; ready: boolean }
  | { kind: 'BOT'; level: BotLevel };

/** Rooms whose seats still count as "the room you are in". */
const OPEN_STATUSES = [RoomStatus.LOBBY, RoomStatus.PLAYING];

const ROOM_SELECT = {
  id: true,
  code: true,
  hostId: true,
  status: true,
  gameType: true,
  ruleConfig: true,
  rematchUntil: true,
  seats: {
    select: {
      seat: true,
      userId: true,
      isBot: true,
      botLevel: true,
      ready: true,
      user: { select: PUBLIC_USER_SELECT },
    },
    orderBy: { seat: 'asc' },
  },
} satisfies Prisma.RoomSelect;

type SelectedRoom = Prisma.RoomGetPayload<{ select: typeof ROOM_SELECT }>;

function toRoomRecord(room: SelectedRoom): RoomRecord {
  return {
    ...room,
    seats: room.seats.map((seat) => ({
      ...seat,
      user: seat.user === null ? null : toPublicUser(seat.user),
    })),
  };
}

function occupantData(occupant: SeatOccupant) {
  switch (occupant.kind) {
    case 'EMPTY':
      return { userId: null, isBot: false, botLevel: null, ready: false };
    case 'HUMAN':
      return { userId: occupant.userId, isBot: false, botLevel: null, ready: occupant.ready };
    case 'BOT':
      return { userId: null, isBot: true, botLevel: occupant.level, ready: true };
  }
}

type Tx = Prisma.TransactionClient;

/**
 * The reads and writes one lobby change makes while it holds the room's lock (see
 * {@link RoomsRepository.inRoomLock}).
 */
export class RoomsTx {
  constructor(private readonly tx: Tx) {}

  /** Takes the room's advisory lock; every change to one room runs behind it, one at a time. */
  async lockRoom(roomId: string): Promise<void> {
    await this.tx
      .$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`rooms:${roomId}`}, 0))`;
  }

  /**
   * Takes a player's advisory lock, before any room lock (see {@link RoomsRepository.transaction}),
   * so the same player can't join or create two rooms at once.
   */
  async lockPlayer(userId: string): Promise<void> {
    await this.tx
      .$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`room-player:${userId}`}, 0))`;
  }

  async findRoom(roomId: string): Promise<RoomRecord | null> {
    const room = await this.tx.room.findUnique({ where: { id: roomId }, select: ROOM_SELECT });
    return room === null ? null : toRoomRecord(room);
  }

  async findRoomIdByCode(code: string): Promise<string | null> {
    const room = await this.tx.room.findUnique({ where: { code }, select: { id: true } });
    return room?.id ?? null;
  }

  /** The open room (lobby or match) a player sits in, if any. */
  async openRoomIdOf(userId: string): Promise<string | null> {
    const seat = await this.tx.roomSeat.findFirst({
      where: { userId, room: { status: { in: OPEN_STATUSES } } },
      select: { roomId: true },
    });
    return seat?.roomId ?? null;
  }

  async codeExists(code: string): Promise<boolean> {
    return (await this.tx.room.count({ where: { code } })) > 0;
  }

  /** A new lobby with the host ready in seat 0 and seats 1-3 empty. */
  async createRoom(
    hostId: string,
    code: string,
    gameType: GameType,
    rules: Prisma.InputJsonObject,
  ): Promise<string> {
    const room = await this.tx.room.create({
      data: {
        code,
        hostId,
        gameType,
        ruleConfig: rules,
        seats: {
          create: [0, 1, 2, 3].map((seat) =>
            seat === 0
              ? { seat, ...occupantData({ kind: 'HUMAN', userId: hostId, ready: true }) }
              : { seat, ...occupantData({ kind: 'EMPTY' }) },
          ),
        },
      },
      select: { id: true },
    });
    return room.id;
  }

  async setSeat(roomId: string, seat: number, occupant: SeatOccupant): Promise<void> {
    await this.tx.roomSeat.update({
      where: { roomId_seat: { roomId, seat } },
      data: occupantData(occupant),
    });
  }

  /**
   * Moves a player to another seat. Two updates, because (roomId, userId) is unique: the old seat
   * is emptied before the new one is filled.
   */
  async moveSeat(roomId: string, from: number, to: number, userId: string, ready: boolean) {
    await this.setSeat(roomId, from, { kind: 'EMPTY' });
    await this.setSeat(roomId, to, { kind: 'HUMAN', userId, ready });
  }

  async setHost(roomId: string, hostId: string): Promise<void> {
    await this.tx.room.update({ where: { id: roomId }, data: { hostId } });
  }

  async setStatus(roomId: string, status: RoomStatus): Promise<void> {
    await this.tx.room.update({ where: { id: roomId }, data: { status } });
  }

  /**
   * A new match of the room, playing the room's game, with who plays each seat as it is dealt (its
   * history, LAM-62).
   */
  async createMatch(
    roomId: string,
    gameType: GameType,
    players: readonly MatchSeatPlayer[],
  ): Promise<string> {
    const match = await this.tx.match.create({
      data: { roomId, gameType, players: { create: players.map((player) => ({ ...player })) } },
      select: { id: true },
    });
    return match.id;
  }

  /** The room's match still being played, if any. */
  async currentMatchId(roomId: string): Promise<string | null> {
    const match = await this.tx.match.findFirst({
      where: { roomId, endedAt: null },
      orderBy: { startedAt: 'desc' },
      select: { id: true },
    });
    return match?.id ?? null;
  }

  /** Whether the room has played a match to its end, so the same table may play again. */
  async hasFinishedMatch(roomId: string): Promise<boolean> {
    const count = await this.tx.match.count({
      where: { roomId, endedAt: { not: null }, finalScores: { not: Prisma.DbNull } },
    });
    return count > 0;
  }

  /** Opens (a date) or closes (null) the room's rematch window. */
  async setRematchUntil(roomId: string, until: Date | null): Promise<void> {
    await this.tx.room.update({ where: { id: roomId }, data: { rematchUntil: until } });
  }

  /** The house rules the room's next match starts with (LAM-68). */
  async setRules(roomId: string, rules: Prisma.InputJsonObject): Promise<void> {
    await this.tx.room.update({ where: { id: roomId }, data: { ruleConfig: rules } });
  }

  /** Every player but the host is not ready any more. */
  async clearReady(roomId: string, hostId: string): Promise<void> {
    await this.tx.roomSeat.updateMany({
      where: { roomId, ready: true, NOT: { userId: hostId } },
      data: { ready: false },
    });
  }

  /** Records (or refreshes) an invitation; the newest invite to a room wins. */
  async upsertInvite(roomId: string, fromId: string, toId: string): Promise<Date> {
    const createdAt = new Date();
    await this.tx.roomInvite.upsert({
      where: { roomId_toId: { roomId, toId } },
      create: { roomId, fromId, toId, createdAt },
      update: { fromId, createdAt },
    });
    return createdAt;
  }

  async hasInvite(roomId: string, toId: string): Promise<boolean> {
    return (await this.tx.roomInvite.count({ where: { roomId, toId } })) > 0;
  }

  async deleteInvite(roomId: string, toId: string): Promise<void> {
    await this.tx.roomInvite.deleteMany({ where: { roomId, toId } });
  }

  async deleteInvites(roomId: string): Promise<void> {
    await this.tx.roomInvite.deleteMany({ where: { roomId } });
  }
}

@Injectable()
export class RoomsRepository {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Runs `work` in one transaction. Threat: two players taking the last seat at once, or the host
   * starting while someone leaves, would race past each other's checks. `work` takes the locks it
   * needs through {@link RoomsTx}: a player lock first (joining or creating, so one player can't
   * end up in two rooms), then the room lock. Nothing takes a player lock after a room lock, so
   * the order can't deadlock. Locks are released at commit or rollback.
   */
  transaction<T>(work: (tx: RoomsTx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction((tx) => work(new RoomsTx(tx)));
  }

  async findRoom(roomId: string): Promise<RoomRecord | null> {
    const room = await this.prisma.room.findUnique({ where: { id: roomId }, select: ROOM_SELECT });
    return room === null ? null : toRoomRecord(room);
  }

  /** Lobbies waiting on a rematch, with the time their window closes (for after a restart). */
  async rematchWindows(): Promise<{ id: string; rematchUntil: Date }[]> {
    const rooms = await this.prisma.room.findMany({
      where: { status: RoomStatus.LOBBY, rematchUntil: { not: null } },
      select: { id: true, rematchUntil: true },
    });
    return rooms.flatMap(({ id, rematchUntil }) =>
      rematchUntil === null ? [] : [{ id, rematchUntil }],
    );
  }

  /** Pending invitations to a player, newest first, only to lobbies that still take players. */
  async listInvitesFor(userId: string): Promise<InviteRecord[]> {
    const invites = await this.prisma.roomInvite.findMany({
      where: { toId: userId, room: { status: RoomStatus.LOBBY } },
      select: {
        roomId: true,
        createdAt: true,
        room: { select: { gameType: true } },
        from: { select: PUBLIC_USER_SELECT },
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'asc' }],
    });
    return invites.map(({ roomId, createdAt, room, from }) => ({
      roomId,
      gameType: room.gameType,
      from: toPublicUser(from),
      createdAt,
    }));
  }
}
