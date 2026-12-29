import {
  Inject,
  Injectable,
  Logger,
  type OnApplicationBootstrap,
  type OnModuleDestroy,
} from '@nestjs/common';

import { gameFor, type DealSource, type Seat } from '@lamma/engine';
import {
  actionSchemaFor,
  MatchErrorCode,
  MatchServerEvent,
  type MatchAck,
  type MatchActionPayload,
  type MatchErrorPayload,
} from '@lamma/shared';

import { gameConfigOf } from '../game/game-config';
import { PresenceService } from '../presence/presence.service';
import { MatchRuntime, roundWritesOf, type SeatPlayer } from './match-runtime';
import { MatchEvents } from './match.events';
import { MatchRepository, type MatchRecord } from './match.repository';
import { MATCH_RANDOMNESS, MATCH_TIMING, type MatchTiming } from './match.tokens';

import type { SupportedGames } from '../game/supported-games';
import type { Prisma } from '../generated/prisma/client';
import type { Socket } from 'socket.io';

/** Told when a match ended and its room is back in the lobby. */
export type MatchEndedListener = (roomId: string, matchId: string) => void;

function seatPlayersOf(record: MatchRecord): SeatPlayer[] {
  return record.seats.map((seat) => ({
    seat: seat.seat as Seat,
    userId: seat.userId,
    difficulty: seat.botLevel === 'EASY' ? 'easy' : 'normal',
  }));
}

function refused(code: string, message: string): MatchAck {
  return { ok: false, error: { code, message } };
}

function notFound(clientSeq: number | null): MatchErrorPayload {
  return { clientSeq, code: MatchErrorCode.MATCH_NOT_FOUND, message: 'This match is not live' };
}

/**
 * Runs every live match of this API instance (LAM-59; one instance in v1, Standards §9). A room's
 * start hands its new match here; a restart picks every unfinished match up from its snapshot.
 */
@Injectable()
export class MatchService implements OnApplicationBootstrap, OnModuleDestroy {
  private readonly logger = new Logger(MatchService.name);
  private readonly runtimes = new Map<string, MatchRuntime>();
  private readonly byRoom = new Map<string, string>();
  /** The matches each socket joined, to tell them when it drops. */
  private readonly joined = new Map<string, { userId: string; matchIds: Set<string> }>();
  private readonly endedListeners: MatchEndedListener[] = [];
  private closing = false;

  constructor(
    private readonly repository: MatchRepository,
    private readonly events: MatchEvents,
    private readonly presence: PresenceService,
    @Inject(MATCH_TIMING) private readonly timing: MatchTiming,
    @Inject(MATCH_RANDOMNESS) private readonly randomness: DealSource,
  ) {}

  onMatchEnded(listener: MatchEndedListener): void {
    this.endedListeners.push(listener);
  }

  /** Restores every unfinished match after a restart. One broken match never stops the others. */
  async onApplicationBootstrap(): Promise<void> {
    for (const matchId of await this.repository.liveMatchIds()) {
      try {
        await this.resume(matchId);
      } catch (error) {
        this.logger.error({ err: error, matchId }, 'Could not resume a match');
      }
    }
  }

  async onModuleDestroy(): Promise<void> {
    this.closing = true;
    const runtimes = [...this.runtimes.values()];
    runtimes.forEach((runtime) => {
      runtime.stop();
    });
    await Promise.all(runtimes.map((runtime) => runtime.idle()));
  }

  /**
   * Deals the first round of a match the room just started: a random first
   * dealer, a fresh shuffle and its commitment. Never throws: a failure is logged and the match
   * simply does not go live.
   */
  async start(matchId: string): Promise<void> {
    try {
      const record = await this.repository.findLive(matchId);
      if (record?.snapshot !== null || this.runtimes.has(matchId)) {
        return;
      }
      const game = gameFor(record.gameType);
      const config = gameConfigOf(game.type, record.ruleConfig);
      const firstDealer = this.randomness.rng.randomInt(4) as Seat;
      const { state, events } = game.start(config, this.randomness, firstDealer);
      const version = await this.repository.begin(
        matchId,
        game.toSnapshot(state) as Prisma.InputJsonValue,
        roundWritesOf(game, state, events),
      );
      this.track(
        new MatchRuntime(
          matchId,
          record.roomId,
          game,
          seatPlayersOf(record),
          state,
          version,
          this.deps(),
        ),
      ).start(events);
    } catch (error) {
      this.logger.error({ err: error, matchId }, 'Could not start a match');
    }
  }

  /**
   * `match:join` (and every reconnect): subscribes the socket to the match and sends its view.
   * Identity comes from the token; only a seated player gets in, and only with an app that has a
   * table for the match's game.
   */
  async join(
    socket: Socket,
    userId: string,
    matchId: string,
    games: SupportedGames,
  ): Promise<MatchAck> {
    const runtime = this.runtimes.get(matchId);
    if (runtime === undefined) {
      return refused(MatchErrorCode.MATCH_NOT_FOUND, 'This match is not live');
    }
    const seat = runtime.seatOf(userId);
    if (seat === null) {
      return refused(MatchErrorCode.NOT_IN_MATCH, 'You have no seat at this match');
    }
    if (!games.includes(runtime.gameType)) {
      return refused(MatchErrorCode.APP_UPDATE_REQUIRED, 'Update the app to play this game');
    }
    await this.events.subscribe(socket, matchId, userId);
    const entry = this.joined.get(socket.id) ?? { userId, matchIds: new Set<string>() };
    this.joined.set(socket.id, entry);
    if (!entry.matchIds.has(matchId)) {
      entry.matchIds.add(matchId);
      runtime.connected(userId);
    }
    socket.emit(MatchServerEvent.VIEW, runtime.viewFor(seat));
    return { ok: true, seat };
  }

  /**
   * `match:action`: a player's move, refused with a {@link MatchErrorPayload} or played. The payload
   * is untrusted until the match's own game has described it: a move of another game goes no further
   * than here, and unknown fields are dropped.
   */
  async act(userId: string, payload: MatchActionPayload): Promise<MatchErrorPayload | null> {
    const runtime = this.runtimes.get(payload.matchId);
    if (runtime === undefined) return notFound(payload.clientSeq);
    const action = actionSchemaFor(runtime.gameType).safeParse(payload.action);
    if (!action.success) {
      return {
        clientSeq: payload.clientSeq,
        code: MatchErrorCode.VALIDATION_ERROR,
        message: action.error.issues.map((issue) => issue.message).join('; '),
      };
    }
    return runtime.act(userId, action.data, payload.clientSeq);
  }

  /** A socket dropped. Ignored while shutting down: those players did not leave, the server did. */
  disconnected(socketId: string): void {
    const entry = this.joined.get(socketId);
    this.joined.delete(socketId);
    if (this.closing || entry === undefined) return;
    for (const matchId of entry.matchIds) {
      this.runtimes.get(matchId)?.disconnected(entry.userId);
    }
  }

  /**
   * The player left the room mid-match: a bot finishes their seat. When the last player leaves
   * (the room closed), the match is abandoned.
   */
  async playerLeft(roomId: string, userId: string): Promise<void> {
    const matchId = this.byRoom.get(roomId);
    const runtime = matchId === undefined ? undefined : this.runtimes.get(matchId);
    if (runtime === undefined) return;
    this.events.detach(runtime.matchId, userId);
    if (runtime.leave(userId) > 0) return;
    runtime.stop();
    this.untrack(runtime);
    try {
      await runtime.idle();
      await this.repository.abandon(runtime.matchId);
    } catch (error) {
      this.logger.error({ err: error, matchId: runtime.matchId }, 'Could not abandon a match');
    }
  }

  /** The live match of a room, if any (tests and diagnostics). */
  matchOfRoom(roomId: string): string | null {
    return this.byRoom.get(roomId) ?? null;
  }

  private async resume(matchId: string): Promise<void> {
    const record = await this.repository.findLive(matchId);
    if (record?.snapshot == null || this.runtimes.has(matchId)) return;
    const game = gameFor(record.gameType);
    const state = game.fromSnapshot(record.snapshot.state);
    this.track(
      new MatchRuntime(
        matchId,
        record.roomId,
        game,
        seatPlayersOf(record),
        state,
        record.snapshot.version,
        this.deps(),
      ),
    ).resume();
  }

  /** Swaps a runtime that lost a write race for one built from the stored match. */
  private async reload(runtime: MatchRuntime): Promise<void> {
    this.untrack(runtime);
    if (this.closing) return;
    try {
      await this.resume(runtime.matchId);
    } catch (error) {
      this.logger.error({ err: error, matchId: runtime.matchId }, 'Could not reload a match');
    }
  }

  private track(runtime: MatchRuntime): MatchRuntime {
    this.runtimes.set(runtime.matchId, runtime);
    this.byRoom.set(runtime.roomId, runtime.matchId);
    return runtime;
  }

  private untrack(runtime: MatchRuntime): void {
    this.runtimes.delete(runtime.matchId);
    this.byRoom.delete(runtime.roomId);
  }

  private deps() {
    return {
      repository: this.repository,
      outbox: this.events,
      timing: this.timing,
      randomness: this.randomness,
      logger: this.logger,
      onEnded: (runtime: MatchRuntime) => {
        this.ended(runtime);
      },
      onConflict: (runtime: MatchRuntime) => {
        void this.reload(runtime);
      },
    };
  }

  /** GAME_RULES §7 — the room is back in its lobby: presence says IN_ROOM again. */
  private ended(runtime: MatchRuntime): void {
    this.untrack(runtime);
    const players = runtime.players();
    this.events.close(runtime.matchId, players);
    void this.presence.refresh(players);
    for (const listener of this.endedListeners) {
      listener(runtime.roomId, runtime.matchId);
    }
  }
}
