import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  type OnModuleDestroy,
  type OnModuleInit,
} from '@nestjs/common';

import {
  ErrorCode,
  REMATCH_SECONDS,
  rulesSchemaFor,
  type BotLevel,
  type CreateRoomResult,
  type GameRules,
  type GameType,
  type LobbyState,
  type MyRoom as MyOpenRoom,
  type RoomInvite,
} from '@lamma/shared';

import { FriendsRepository, type PublicUserRecord } from '../friends/friends.repository';
import { requireGame, type SupportedGames } from '../game/supported-games';
import { RoomStatus } from '../generated/prisma/client';
import { MatchService } from '../match/match.service';
import { PresenceService } from '../presence/presence.service';
import { RulesService } from '../rules/rules.service';
import { isEmptySeat, toLobbyState } from './lobby-state';
import { RoomCodeGenerator } from './room-code';
import { RoomsEvents } from './rooms.events';
import {
  RoomsRepository,
  type MatchSeatPlayer,
  type RoomRecord,
  type RoomsTx,
  type SeatRecord,
} from './rooms.repository';

/** Tries before giving up on finding an unused room code (a clash is about 1 in 887 million). */
const CODE_ATTEMPTS = 10;

function roomNotFound(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Room not found' });
}

function notInRoom(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'You are not in a room' });
}

function roomStarted(): ConflictException {
  return new ConflictException({
    code: ErrorCode.ROOM_STARTED,
    message: 'This room has already started',
  });
}

/**
 * House rules as the room's game knows them.
 *
 * @throws BadRequestException `VALIDATION_ERROR` for anything else, another game's rules included.
 */
function rulesFor(gameType: GameType, ruleConfig: unknown): GameRules {
  const parsed = rulesSchemaFor(gameType).safeParse(ruleConfig);
  if (!parsed.success) {
    throw new BadRequestException({
      code: ErrorCode.VALIDATION_ERROR,
      message: parsed.error.issues.map((issue) => issue.message).join('; '),
    });
  }
  return parsed.data;
}

function seatTaken(): ConflictException {
  return new ConflictException({ code: ErrorCode.SEAT_TAKEN, message: 'That seat is taken' });
}

function seatOf(room: RoomRecord, userId: string): SeatRecord | undefined {
  return room.seats.find((seat) => seat.userId === userId);
}

function seatAt(room: RoomRecord, seat: number): SeatRecord {
  const found = room.seats.find((s) => s.seat === seat);
  if (found === undefined) {
    throw new Error(`Room ${room.id} has no seat ${String(seat)}`);
  }
  return found;
}

function requireHost(room: RoomRecord, userId: string): void {
  if (room.hostId !== userId) {
    throw new ForbiddenException({
      code: ErrorCode.NOT_HOST,
      message: 'Only the host can do this',
    });
  }
}

/** A lobby change that ran inside the lock may have events to send once it has committed. */
type AfterCommit = () => void;

/** A seat that holds a player. */
type HumanSeat = SeatRecord & { userId: string };

function isHuman(seat: SeatRecord): seat is HumanSeat {
  return seat.userId !== null;
}

/** The room the caller sits in, read under its lock, with the caller's seat. */
interface MyRoom {
  room: RoomRecord;
  me: HumanSeat;
}

/**
 * Rooms and their lobby (LAM-58): one open room per player, the host runs the lobby, and every
 * change ends in a `room:state` broadcast to the room's members.
 *
 * Every change runs in one transaction behind the room's lock (and the player's lock when they
 * join or create), and events go out only after it commits, so nobody hears about a change that
 * was rolled back.
 */
@Injectable()
export class RoomsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(RoomsService.name);
  /** Rematch windows by room: when one closes, the match starts without who wasn't ready. */
  private readonly rematchTimers = new Map<string, NodeJS.Timeout>();

  constructor(
    private readonly rooms: RoomsRepository,
    private readonly friends: FriendsRepository,
    private readonly events: RoomsEvents,
    private readonly codes: RoomCodeGenerator,
    private readonly presence: PresenceService,
    private readonly matches: MatchService,
    private readonly rules: RulesService,
  ) {}

  /** GAME_RULES §7 — when a match ends its room is a lobby again; its members see it at once. */
  async onModuleInit(): Promise<void> {
    this.matches.onMatchEnded((roomId) => {
      void this.broadcastLobby(roomId);
    });
    // Rematch windows outlive a restart: their end is stored with the room.
    try {
      for (const { id, rematchUntil } of await this.rooms.rematchWindows()) {
        this.scheduleRematch(id, rematchUntil);
      }
    } catch (error) {
      this.logger.error({ err: error }, 'Could not resume rematch windows');
    }
  }

  onModuleDestroy(): void {
    for (const timer of this.rematchTimers.values()) {
      clearTimeout(timer);
    }
    this.rematchTimers.clear();
  }

  /**
   * Opens a lobby for one game (LAM-71; it never changes, a rematch included) with the caller as
   * host in seat 0, playing the host's default house rules of that game (LAM-68), else the standard
   * rules.
   *
   * @throws ForbiddenException before the caller has picked a username.
   * @throws ConflictException `ALREADY_IN_ROOM` when they already sit in an open room;
   *   `APP_UPDATE_REQUIRED` when their app can't show the game they ask for.
   */
  async create(
    userId: string,
    gameType: GameType,
    games: SupportedGames,
  ): Promise<CreateRoomResult> {
    requireGame(games, gameType);
    await this.requirePlayer(userId);
    await this.leaveIdleLobby(userId, () => false);
    const { ruleConfig } = await this.rules.defaultFor(userId, gameType);
    const created = await this.rooms.transaction(async (tx) => {
      await tx.lockPlayer(userId);
      if ((await tx.openRoomIdOf(userId)) !== null) {
        throw alreadyInRoom();
      }
      const code = await this.unusedCode(tx);
      const id = await tx.createRoom(userId, code, gameType, { ...ruleConfig });
      return { id, code };
    });
    this.presenceChanged([userId]);
    return created;
  }

  /**
   * The open room the caller sits in (Dec 31), with the match it plays, so the app can take them
   * back to it; null when they sit in none.
   */
  async mine(userId: string): Promise<MyOpenRoom> {
    const found = await this.rooms.transaction(async (tx) => {
      const roomId = await tx.openRoomIdOf(userId);
      const room = roomId === null ? null : await tx.findRoom(roomId);
      if (room === null || room.status === RoomStatus.CLOSED) return null;
      return { room, matchId: await tx.currentMatchId(room.id) };
    });
    if (found === null) return { room: null };
    const { room, matchId } = found;
    const playing = room.status === RoomStatus.PLAYING;
    return {
      room: {
        id: room.id,
        code: room.code,
        status: playing ? 'PLAYING' : 'LOBBY',
        gameType: room.gameType,
        matchId: playing ? matchId : null,
      },
    };
  }

  /**
   * Before the caller opens or joins another room (Dec 31): the lobby a finished match left them
   * in, with no rematch waiting, is one they walked away from, so they leave it rather than hear
   * that they are still in a room. Any other lobby or a match still being played is not left
   * without asking: they get `ALREADY_IN_ROOM`, and the app offers to go back or to leave. [keep]
   * says which room is the one they are going to, kept as it is.
   */
  private async leaveIdleLobby(userId: string, keep: (room: RoomRecord) => boolean): Promise<void> {
    const room = await this.rooms.transaction(async (tx) => {
      const roomId = await tx.openRoomIdOf(userId);
      const found = roomId === null ? null : await tx.findRoom(roomId);
      if (found?.status !== RoomStatus.LOBBY || found.rematchUntil !== null) return null;
      return (await tx.hasFinishedMatch(found.id)) ? found : null;
    });
    if (room === null || keep(room)) return;
    try {
      await this.leave(userId);
    } catch (error) {
      // They left meanwhile: nothing to do.
      if (!(error instanceof NotFoundException)) throw error;
    }
  }

  /**
   * The lobby view of a room the caller sits in. Anyone else gets 404, so room ids can't be probed.
   *
   * @throws ConflictException `APP_UPDATE_REQUIRED` when the caller's app can't show its game (they
   *   took the seat with another one).
   */
  async get(userId: string, roomId: string, games: SupportedGames): Promise<LobbyState> {
    const room = await this.rooms.findRoom(roomId);
    if (room === null || seatOf(room, userId) === undefined) {
      throw roomNotFound();
    }
    requireGame(games, room.gameType);
    return toLobbyState(room);
  }

  /**
   * Takes a seat in the lobby the code opens: the first empty seat, else one a bot holds.
   *
   * @throws NotFoundException for an unknown code or a closed room.
   * @throws ConflictException `ROOM_FULL`, `ROOM_STARTED`, `ALREADY_IN_ROOM` or
   *   `APP_UPDATE_REQUIRED`.
   */
  async joinByCode(userId: string, code: string, games: SupportedGames): Promise<LobbyState> {
    await this.requirePlayer(userId);
    await this.leaveIdleLobby(userId, (room) => room.code === code);
    const state = await this.rooms.transaction(async (tx) => {
      await tx.lockPlayer(userId);
      const roomId = await tx.findRoomIdByCode(code);
      if (roomId === null) {
        throw new NotFoundException({
          code: ErrorCode.NOT_FOUND,
          message: 'No room with that code',
        });
      }
      return this.seatPlayer(tx, userId, roomId, games);
    });
    this.events.state(state);
    this.presenceChanged([userId]);
    return state;
  }

  /**
   * Answers an invitation. Declining just drops it; accepting joins like a code would.
   *
   * @returns the lobby after accepting, or null after declining.
   * @throws NotFoundException when accepting an invitation the caller doesn't have.
   * @throws ConflictException as {@link joinByCode}. After `APP_UPDATE_REQUIRED` the invitation is
   *   still there, to accept once the app is updated.
   */
  async respondToInvite(
    userId: string,
    roomId: string,
    accept: boolean,
    games: SupportedGames,
  ): Promise<LobbyState | null> {
    if (!accept) {
      await this.rooms.transaction((tx) => tx.deleteInvite(roomId, userId));
      return null;
    }
    await this.requirePlayer(userId);
    if (await this.rooms.transaction((tx) => tx.hasInvite(roomId, userId))) {
      await this.leaveIdleLobby(userId, (room) => room.id === roomId);
    }
    const state = await this.rooms.transaction(async (tx) => {
      await tx.lockPlayer(userId);
      if (!(await tx.hasInvite(roomId, userId))) {
        throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Invite not found' });
      }
      return this.seatPlayer(tx, userId, roomId, games);
    });
    this.events.state(state);
    this.presenceChanged([userId]);
    return state;
  }

  /**
   * Invites friends to the caller's lobby. Any member may invite; players already seated are
   * skipped. Each invitee hears `invite:received` on their own connections.
   *
   * @throws ForbiddenException `NOT_FRIENDS` if any of them isn't the caller's friend (nobody is
   *   invited then), so strangers can't be messaged through rooms.
   */
  async invite(userId: string, userIds: readonly string[]): Promise<void> {
    const me = await this.requirePlayer(userId);
    const targets = [...new Set(userIds)];
    const { friends } = await this.friends.relationsWith(userId, targets);
    if (targets.some((id) => !friends.has(id))) {
      throw new ForbiddenException({
        code: ErrorCode.NOT_FRIENDS,
        message: 'You can only invite your friends',
      });
    }
    const sent = await this.rooms.transaction(async (tx) => {
      const { room } = await this.lockMyRoom(tx, userId);
      requireLobby(room);
      const invites: { toId: string; invite: RoomInvite }[] = [];
      for (const toId of targets.filter((id) => seatOf(room, id) === undefined)) {
        const createdAt = await tx.upsertInvite(room.id, userId, toId);
        invites.push({
          toId,
          invite: {
            roomId: room.id,
            gameType: room.gameType,
            from: me,
            createdAt: createdAt.toISOString(),
          },
        });
      }
      return invites;
    });
    for (const { toId, invite } of sent) {
      this.events.invite(toId, invite);
    }
  }

  /** Pending invitations to lobbies that still take players, newest first. */
  async listInvites(userId: string): Promise<RoomInvite[]> {
    const invites = await this.rooms.listInvitesFor(userId);
    return invites.map((invite) => ({
      roomId: invite.roomId,
      gameType: invite.gameType,
      from: invite.from,
      createdAt: invite.createdAt.toISOString(),
    }));
  }

  /** Moves the caller to an empty seat. */
  sit(userId: string, seat: number): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room, me) => {
      if (me.seat !== seat) {
        if (!isEmptySeat(seatAt(room, seat))) {
          throw seatTaken();
        }
        await tx.moveSeat(room.id, me.seat, seat, userId, me.ready);
      }
      return undefined;
    });
  }

  /** Host only: seats a bot in an empty seat. */
  addBot(userId: string, seat: number, level: BotLevel): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      if (!isEmptySeat(seatAt(room, seat))) {
        throw seatTaken();
      }
      await tx.setSeat(room.id, seat, { kind: 'BOT', level });
      return undefined;
    });
  }

  /** Host only: empties a seat a bot holds. */
  removeBot(userId: string, seat: number): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      if (!seatAt(room, seat).isBot) {
        throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'No bot in that seat' });
      }
      await tx.setSeat(room.id, seat, { kind: 'EMPTY' });
      return undefined;
    });
  }

  /** Host only, lobby only: removes a player, who hears `room:kicked` and no more room events. */
  kick(userId: string, targetId: string): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      if (targetId === userId) {
        throw new BadRequestException({
          code: ErrorCode.BAD_REQUEST,
          message: 'Leave the room instead of kicking yourself',
        });
      }
      const target = seatOf(room, targetId);
      if (target === undefined) {
        throw new NotFoundException({
          code: ErrorCode.NOT_FOUND,
          message: 'That player is not in this room',
        });
      }
      await tx.setSeat(room.id, target.seat, { kind: 'EMPTY' });
      return () => {
        this.events.kicked(targetId, room.id);
        this.presenceChanged([targetId]);
      };
    });
  }

  /**
   * Host only, lobby only (LAM-68): the house rules of the next match, validated here because only
   * the room knows its game. Every other player's Ready is cleared, so nobody starts a match under
   * rules they haven't seen. A match under way keeps the rules it started with (they live in its
   * snapshot).
   *
   * @throws BadRequestException `VALIDATION_ERROR` for rules the room's game doesn't have.
   */
  setRules(userId: string, ruleConfig: unknown): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      await tx.setRules(room.id, { ...rulesFor(room.gameType, ruleConfig) });
      await tx.clearReady(room.id, room.hostId);
      return undefined;
    });
  }

  /**
   * During a rematch window the match starts as soon as the last player is ready again.
   */
  setReady(userId: string, ready: boolean): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room, me) => {
      await tx.setSeat(room.id, me.seat, { kind: 'HUMAN', userId, ready });
      if (room.rematchUntil === null || !ready) {
        return undefined;
      }
      const now = await reload(tx, room.id);
      return allReady(now) ? this.beginMatch(tx, now) : undefined;
    });
  }

  /**
   * Host only, after a finished match (LAM-62): the same table plays again. The other players
   * have {@link REMATCH_SECONDS} to press Ready; the match starts once they all have, or when the
   * time runs out, with bots in the seats of anyone who didn't.
   *
   * @throws NotFoundException when the room has not finished a match yet.
   */
  rematch(userId: string): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      if (!(await tx.hasFinishedMatch(room.id))) {
        throw new NotFoundException({
          code: ErrorCode.NOT_FOUND,
          message: 'This room has no finished match to play again',
        });
      }
      if (allReady(room)) {
        return this.beginMatch(tx, room);
      }
      if (room.rematchUntil !== null) {
        return undefined;
      }
      const until = new Date(Date.now() + REMATCH_SECONDS * 1000);
      await tx.setRematchUntil(room.id, until);
      return () => {
        this.scheduleRematch(room.id, until);
      };
    });
  }

  /**
   * Host only: starts the match once every other player is ready. Empty seats get NORMAL bots,
   * open invitations are dropped, and members hear `match:starting` after the final `room:state`.
   *
   * @throws ConflictException `PLAYERS_NOT_READY` while a player has not pressed Ready.
   */
  start(userId: string): Promise<LobbyState> {
    return this.changeMyLobby(userId, async (tx, room) => {
      requireHost(room, userId);
      if (!allReady(room)) {
        throw new ConflictException({
          code: ErrorCode.PLAYERS_NOT_READY,
          message: 'Every player has to be ready',
        });
      }
      return this.beginMatch(tx, room);
    });
  }

  /**
   * Starts the room's match inside the caller's lock: empty seats get NORMAL bots, who plays each
   * seat is recorded with the match, open invitations and any rematch window are dropped. Members
   * hear `match:starting` after the final `room:state`.
   */
  private async beginMatch(tx: RoomsTx, room: RoomRecord): Promise<AfterCommit> {
    const players: MatchSeatPlayer[] = [];
    for (const seat of room.seats) {
      if (seat.userId !== null) {
        players.push({ seat: seat.seat, userId: seat.userId, botLevel: null });
      } else if (seat.isBot && seat.botLevel !== null) {
        players.push({ seat: seat.seat, userId: null, botLevel: seat.botLevel });
      } else {
        await tx.setSeat(room.id, seat.seat, { kind: 'BOT', level: 'NORMAL' });
        players.push({ seat: seat.seat, userId: null, botLevel: 'NORMAL' });
      }
    }
    const matchId = await tx.createMatch(room.id, room.gameType, players);
    await tx.setStatus(room.id, RoomStatus.PLAYING);
    await tx.deleteInvites(room.id);
    if (room.rematchUntil !== null) {
      await tx.setRematchUntil(room.id, null);
    }
    return () => {
      this.clearRematch(room.id);
      this.events.matchStarting(room.id, matchId);
      this.presenceChanged(room.seats.flatMap((seat) => seat.userId ?? []));
      // The match deals its first round and runs from here (LAM-59); it never throws.
      void this.matches.start(matchId);
    };
  }

  private scheduleRematch(roomId: string, until: Date): void {
    this.clearRematch(roomId);
    const timer = setTimeout(
      () => {
        this.rematchTimers.delete(roomId);
        void this.closeRematch(roomId);
      },
      Math.max(0, until.getTime() - Date.now()),
    );
    timer.unref();
    this.rematchTimers.set(roomId, timer);
  }

  private clearRematch(roomId: string): void {
    clearTimeout(this.rematchTimers.get(roomId));
    this.rematchTimers.delete(roomId);
  }

  /**
   * The rematch window ran out: players who are still not ready give their seat to a NORMAL bot
   * and hear `room:replaced`, and the match starts. Nothing happens if the match already started,
   * the room closed or the window was moved.
   */
  private async closeRematch(roomId: string): Promise<void> {
    try {
      const outcome = await this.rooms.transaction(async (tx) => {
        await tx.lockRoom(roomId);
        const room = await tx.findRoom(roomId);
        if (
          room?.status !== RoomStatus.LOBBY ||
          room.rematchUntil === null ||
          room.rematchUntil.getTime() > Date.now()
        ) {
          return null;
        }
        const replaced = room.seats.filter(isHuman).filter((seat) => !isReady(room, seat));
        for (const seat of replaced) {
          await tx.setSeat(room.id, seat.seat, { kind: 'BOT', level: 'NORMAL' });
        }
        const after = await this.beginMatch(tx, await reload(tx, room.id));
        return {
          state: toLobbyState(await reload(tx, room.id)),
          replaced: replaced.map((seat) => seat.userId),
          after,
        };
      });
      if (outcome === null) {
        return;
      }
      for (const userId of outcome.replaced) {
        this.events.replaced(userId, roomId);
      }
      this.events.state(outcome.state);
      outcome.after();
      this.presenceChanged(outcome.replaced);
    } catch (error) {
      this.logger.error({ err: error, roomId }, 'Could not start the rematch');
    }
  }

  /**
   * Leaves the caller's room. In the lobby the seat empties; during a match a NORMAL bot takes
   * over the seat so the others can finish. A leaving host passes the room to the player in the
   * lowest seat; when no player is left the room closes and its members hear `room:closed`.
   */
  async leave(userId: string): Promise<void> {
    const outcome = await this.rooms.transaction(async (tx) => {
      const { room, me } = await this.lockMyRoom(tx, userId);
      const inLobby = room.status === RoomStatus.LOBBY;
      await tx.setSeat(
        room.id,
        me.seat,
        inLobby ? { kind: 'EMPTY' } : { kind: 'BOT', level: 'NORMAL' },
      );
      const others = room.seats.filter(isHuman).filter((seat) => seat.userId !== userId);
      const [nextHost] = others;
      if (nextHost === undefined) {
        await tx.setStatus(room.id, RoomStatus.CLOSED);
        await tx.deleteInvites(room.id);
        return { roomId: room.id, state: null, playing: !inLobby };
      }
      if (room.hostId === userId) {
        await tx.setHost(room.id, nextHost.userId);
        if (inLobby) {
          // The host is always ready: they are the one who starts.
          await tx.setSeat(room.id, nextHost.seat, {
            kind: 'HUMAN',
            userId: nextHost.userId,
            ready: true,
          });
        }
      }
      return {
        roomId: room.id,
        state: toLobbyState(await reload(tx, room.id)),
        playing: !inLobby,
      };
    });
    if (outcome.playing) {
      // A bot plays the seat to the end; with nobody left the match is abandoned.
      void this.matches.playerLeft(outcome.roomId, userId);
    }
    if (outcome.state === null) {
      // Everyone still listening, the leaver's own connections included, hears the close.
      this.events.closed(outcome.roomId);
    } else {
      this.events.detach(userId, outcome.roomId);
      this.events.state(outcome.state);
    }
    this.presenceChanged([userId]);
  }

  /** Sends a room's lobby to its members after a change made outside a lobby action. */
  private async broadcastLobby(roomId: string): Promise<void> {
    try {
      const room = await this.rooms.findRoom(roomId);
      if (room !== null) this.events.state(toLobbyState(room));
    } catch (error) {
      this.logger.error({ err: error, roomId }, 'Could not send the lobby');
    }
  }

  /**
   * Friends see IN_ROOM / IN_MATCH / ONLINE follow these players. Not awaited: the room change
   * is already committed and presence never fails it.
   */
  private presenceChanged(userIds: readonly string[]): void {
    void this.presence.refresh(userIds);
  }

  /** The caller's public profile; only players with a username can play in rooms. */
  private async requirePlayer(userId: string): Promise<PublicUserRecord> {
    const me = await this.friends.findPublicUser(userId);
    if (me === null) {
      throw new ForbiddenException({
        code: ErrorCode.FORBIDDEN,
        message: 'Pick a username before you play',
      });
    }
    return me;
  }

  private async unusedCode(tx: RoomsTx): Promise<string> {
    for (let attempt = 0; attempt < CODE_ATTEMPTS; attempt += 1) {
      const code = this.codes.next();
      if (!(await tx.codeExists(code))) {
        return code;
      }
    }
    throw new Error('Could not find an unused room code');
  }

  /** Seats a player who holds the room's code or an invitation; the caller holds their lock. */
  private async seatPlayer(
    tx: RoomsTx,
    userId: string,
    roomId: string,
    games: SupportedGames,
  ): Promise<LobbyState> {
    const current = await tx.openRoomIdOf(userId);
    await tx.lockRoom(roomId);
    const room = await tx.findRoom(roomId);
    if (room === null || room.status === RoomStatus.CLOSED) {
      throw roomNotFound();
    }
    requireGame(games, room.gameType);
    if (seatOf(room, userId) !== undefined) {
      return toLobbyState(room);
    }
    if (current !== null) {
      throw alreadyInRoom();
    }
    requireLobby(room);
    const seat = room.seats.find(isEmptySeat) ?? room.seats.find((s) => s.isBot);
    if (seat === undefined) {
      throw new ConflictException({ code: ErrorCode.ROOM_FULL, message: 'This room is full' });
    }
    await tx.setSeat(roomId, seat.seat, { kind: 'HUMAN', userId, ready: false });
    await tx.deleteInvite(roomId, userId);
    return toLobbyState(await reload(tx, roomId));
  }

  /** Locks and reads the open room the caller sits in. */
  private async lockMyRoom(tx: RoomsTx, userId: string): Promise<MyRoom> {
    const roomId = await tx.openRoomIdOf(userId);
    if (roomId === null) {
      throw notInRoom();
    }
    await tx.lockRoom(roomId);
    const room = await tx.findRoom(roomId);
    // Re-checked under the lock: the player may have left or been kicked meanwhile.
    const me =
      room === null ? undefined : room.seats.filter(isHuman).find((s) => s.userId === userId);
    if (room === null || me === undefined) {
      throw notInRoom();
    }
    return { room, me };
  }

  /**
   * Runs one lobby change on the caller's room, then broadcasts the new `room:state` and any
   * events the change asked for.
   */
  private async changeMyLobby(
    userId: string,
    change: (tx: RoomsTx, room: RoomRecord, me: HumanSeat) => Promise<AfterCommit | undefined>,
  ): Promise<LobbyState> {
    const { state, after } = await this.rooms.transaction(async (tx) => {
      const { room, me } = await this.lockMyRoom(tx, userId);
      requireLobby(room);
      const afterCommit = await change(tx, room, me);
      return { state: toLobbyState(await reload(tx, room.id)), after: afterCommit };
    });
    this.events.state(state);
    after?.();
    return state;
  }
}

function alreadyInRoom(): ConflictException {
  return new ConflictException({
    code: ErrorCode.ALREADY_IN_ROOM,
    message: 'You are already in a room. Leave it first.',
  });
}

/** The host is always ready: they are the one who starts. */
function isReady(room: RoomRecord, seat: HumanSeat): boolean {
  return seat.ready || seat.userId === room.hostId;
}

/** Every player at the table is ready (bots always are). */
function allReady(room: RoomRecord): boolean {
  return room.seats.filter(isHuman).every((seat) => isReady(room, seat));
}

function requireLobby(room: RoomRecord): void {
  if (room.status !== RoomStatus.LOBBY) {
    throw roomStarted();
  }
}

async function reload(tx: RoomsTx, roomId: string): Promise<RoomRecord> {
  const room = await tx.findRoom(roomId);
  if (room === null) {
    throw new Error(`Room ${roomId} vanished inside its own lock`);
  }
  return room;
}
