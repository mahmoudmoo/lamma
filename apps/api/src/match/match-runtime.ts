import {
  EngineError,
  type BotDifficulty,
  type DealSource,
  type GameAction,
  type GameDefinition,
  type GameEvent,
  type GameType,
  type Seat,
} from '@lamma/engine';
import {
  MatchErrorCode,
  type MatchErrorPayload,
  type MatchEventPayload,
  type MatchViewPayload,
} from '@lamma/shared';

import { SnapshotVersionConflictError } from '../game/game-snapshot.repository';

import type { Prisma } from '../generated/prisma/client';
import type { MatchRepository, RoundWrite } from './match.repository';
import type { MatchTiming } from './match.tokens';

/** Who plays a seat. A human seat is played by a bot while its player is away or out of time. */
export interface SeatPlayer {
  readonly seat: Seat;
  /** The player, or null for a bot seat (also once the player left the room, §5.4). */
  userId: string | null;
  /** GAME_RULES §8 — how the seat's bot plays (the stand-in for a human seat plays `normal`). */
  difficulty: BotDifficulty;
}

/** Where the runtime sends what happened. Views go to one player only. */
export interface MatchOutbox {
  view(matchId: string, userId: string, payload: MatchViewPayload): void;
  event(matchId: string, payload: MatchEventPayload): void;
}

export interface MatchLogger {
  warn(message: object, context?: string): void;
  error(message: object, context?: string): void;
}

export interface RuntimeDeps {
  readonly repository: Pick<MatchRepository, 'persist' | 'finish'>;
  readonly outbox: MatchOutbox;
  readonly timing: MatchTiming;
  readonly randomness: DealSource;
  readonly logger: MatchLogger;
  /** Called once, after the match has ended and been saved. */
  readonly onEnded: (runtime: MatchRuntime) => void;
  /**
   * The stored match moved on without this runtime (another writer, or the match is gone). The
   * runtime has stopped; the owner reloads the match from storage rather than overwrite it.
   */
  readonly onConflict: (runtime: MatchRuntime) => void;
}

/** Why a bot played a human seat's move; sent as `AUTO_PLAYED` before the move's events. */
type AutoReason = 'TIMEOUT' | 'AWAY';

const json = (value: unknown): Prisma.InputJsonValue => value as Prisma.InputJsonValue;

/** What a step writes to the `Round` table: the game's own round log, as JSON columns. */
export function roundWritesOf(
  game: GameDefinition,
  state: unknown,
  events: readonly GameEvent[],
): RoundWrite[] {
  return game.roundLog(state, events) as RoundWrite[];
}

/**
 * One live match (LAM-59): the server is the only one who changes it. Every move, a player's or
 * a bot's, runs through one queue, so two moves never interleave; each is checked by the engine,
 * saved (snapshot + rounds, one transaction) and only then sent out, so nobody sees a move the
 * server could lose in a crash.
 *
 * Timers (GAME_RULES §5.4, §8): a bot seat moves after 0.6–1.2 s; a player gets the room's turn
 * timer and, when it runs out, their bot moves for them; while a player is away (no connection),
 * their bot keeps moving for them at bot speed. A timer belongs to the version it was set for and
 * does nothing once another move happened.
 *
 * The runtime knows no game (LAM-70): it reaches the state only through the match's
 * {@link GameDefinition}, so what is in it (tricks, a trump, teams) is the game's business.
 *
 * Secrets: the state holds every hand and the deck; only the game's `viewFor` (one seat's hand) and
 * its events (public) leave this class, and the logs carry ids, seats and move types only.
 */
export class MatchRuntime {
  /** Opaque: made by `game` and only ever handed back to it. */
  private state: unknown;
  private version: number;
  private tail: Promise<unknown> = Promise.resolve();
  private timer: NodeJS.Timeout | null = null;
  /** The version the current turn started at, and when it runs out (players only). */
  private deadline: { version: number; at: number } | null = null;
  private readonly connections = new Map<Seat, number>();
  /** Players whose last connection dropped; until then a player counts as at the table. */
  private readonly away = new Set<Seat>();
  private stopped = false;

  constructor(
    readonly matchId: string,
    readonly roomId: string,
    private readonly game: GameDefinition,
    private readonly seats: readonly SeatPlayer[],
    state: unknown,
    version: number,
    private readonly deps: RuntimeDeps,
  ) {
    this.state = state;
    this.version = version;
  }

  /** Sends the first deal's events and views and starts the clock. */
  start(events: readonly GameEvent[]): void {
    this.schedule();
    this.publish(events);
  }

  /** Picks a match up again after a restart: same state, the clock starts over. */
  resume(): void {
    this.schedule();
    this.publish([]);
  }

  /** What the match plays: decides which moves are read and which apps can show it. */
  get gameType(): GameType {
    return this.game.type;
  }

  /** The players still at the table. */
  players(): string[] {
    return this.seats.flatMap((player) => player.userId ?? []);
  }

  seatOf(userId: string): Seat | null {
    return this.seats.find((player) => player.userId === userId)?.seat ?? null;
  }

  /** The match as `seat` sees it now. */
  viewFor(seat: Seat): MatchViewPayload {
    const deadline = this.deadline?.version === this.version ? this.deadline.at : null;
    return {
      matchId: this.matchId,
      gameType: this.game.type,
      seat,
      version: this.version,
      deadline: deadline === null ? null : new Date(deadline).toISOString(),
      legal: this.game.legalActions(this.state, seat),
      view: this.game.viewFor(this.state, seat),
      // The registry erased the game's types; its moves and view are what the contract says for it.
    } as unknown as MatchViewPayload;
  }

  /** A connection of the player opened; their own clock takes over again from their bot. */
  connected(userId: string): Seat | null {
    const seat = this.seatOf(userId);
    if (seat === null) return null;
    this.connections.set(seat, (this.connections.get(seat) ?? 0) + 1);
    if (this.away.delete(seat)) this.schedule();
    return seat;
  }

  /** A connection dropped; with none left, the seat's bot plays for the player (§5.4). */
  disconnected(userId: string): void {
    const seat = this.seatOf(userId);
    if (seat === null) return;
    const left = (this.connections.get(seat) ?? 0) - 1;
    this.connections.set(seat, Math.max(left, 0));
    if (left <= 0) {
      this.away.add(seat);
      this.schedule();
    }
  }

  /**
   * The player left the room: a NORMAL bot plays the seat to the end (the room made it a bot).
   *
   * @returns the players still at the table.
   */
  leave(userId: string): number {
    const player = this.seats.find((p) => p.userId === userId);
    if (player !== undefined) {
      player.userId = null;
      player.difficulty = 'normal';
      this.connections.delete(player.seat);
      this.away.delete(player.seat);
      this.schedule();
    }
    return this.players().length;
  }

  /**
   * A player's move. Resolves with the refusal, or null once the move is saved and sent.
   * The seat comes from the authenticated player, never from the payload.
   */
  act(userId: string, action: GameAction, clientSeq: number): Promise<MatchErrorPayload | null> {
    return this.enqueue(async () => {
      const seat = this.seatOf(userId);
      if (seat === null) {
        return refusal(clientSeq, MatchErrorCode.NOT_IN_MATCH, 'You have no seat at this match');
      }
      const error = await this.step(seat, action, null);
      if (error === null) return null;
      if (error instanceof EngineError) {
        return {
          ...refusal(clientSeq, MatchErrorCode.ILLEGAL_ACTION, error.message),
          reason: error.code,
        };
      }
      return refusal(clientSeq, MatchErrorCode.INTERNAL_ERROR, 'Something went wrong');
    });
  }

  /** Stops every timer; queued work finishes but schedules nothing new. */
  stop(): void {
    this.stopped = true;
    this.clearTimer();
  }

  /** Resolves once every queued move has run. */
  async idle(): Promise<void> {
    await this.tail;
  }

  private enqueue<T>(work: () => Promise<T>): Promise<T> {
    const run = this.tail.then(work);
    this.tail = run.catch(() => undefined);
    return run;
  }

  /**
   * Applies, saves and sends one move. Returns the engine's refusal, a storage failure (the state
   * is left as it was, and the clock restarts so a bot retries), or null.
   */
  private async step(
    seat: Seat,
    action: GameAction,
    auto: AutoReason | null,
  ): Promise<EngineError | Error | null> {
    const outcome = this.game.apply(this.state, seat, action);
    if (outcome instanceof EngineError) {
      this.deps.logger.warn({
        matchId: this.matchId,
        seat,
        move: action.type,
        reason: outcome.code,
      });
      return outcome;
    }
    const prefix = auto === null ? [] : [{ type: 'AUTO_PLAYED', seat, reason: auto }];
    return this.commit(outcome.state, outcome.events, prefix);
  }

  private async commit(
    next: unknown,
    events: readonly GameEvent[],
    prefix: readonly object[] = [],
  ): Promise<Error | null> {
    try {
      this.version = await this.deps.repository.persist(
        this.matchId,
        json(this.game.toSnapshot(next)),
        this.version,
        roundWritesOf(this.game, next, events),
      );
    } catch (error) {
      if (error instanceof SnapshotVersionConflictError) {
        this.deps.logger.warn({ matchId: this.matchId, version: this.version }, 'Match moved on');
        this.stop();
        this.deps.onConflict(this);
        return error;
      }
      this.deps.logger.error({ err: error, matchId: this.matchId }, 'Could not save a move');
      this.schedule();
      return error instanceof Error ? error : new Error(String(error));
    }
    this.state = next;
    const ended = this.game.status(next) === 'ENDED';
    if (!ended) this.schedule();
    this.publish(events, prefix);
    if (ended) await this.finish();
    return null;
  }

  private async finish(): Promise<void> {
    this.stop();
    try {
      await this.deps.repository.finish(this.matchId, json(this.game.finalStandings(this.state)));
    } catch (error) {
      this.deps.logger.error({ err: error, matchId: this.matchId }, 'Could not end the match');
    }
    this.deps.onEnded(this);
  }

  private publish(events: readonly GameEvent[], prefix: readonly object[] = []): void {
    for (const event of [...prefix, ...events]) {
      this.deps.outbox.event(this.matchId, {
        matchId: this.matchId,
        version: this.version,
        event: event as MatchEventPayload['event'],
      });
    }
    for (const player of this.seats) {
      if (player.userId !== null) {
        this.deps.outbox.view(this.matchId, player.userId, this.viewFor(player.seat));
      }
    }
  }

  /** Sets the one timer the match needs now: the next deal, a bot's move, or a player's clock. */
  private schedule(): void {
    this.clearTimer();
    if (this.stopped) return;
    const status = this.game.status(this.state);
    const version = this.version;
    if (status === 'ENDED') return;
    if (status === 'BETWEEN_ROUNDS') {
      this.setTimer(this.deps.timing.betweenRoundsMs, () => {
        this.dealNext(version);
      });
      return;
    }
    const seat = this.game.turn(this.state);
    if (seat === null) return;
    const player = this.seats.find((p) => p.seat === seat);
    if (player?.userId == null) {
      this.setTimer(this.botDelay(), () => {
        this.botMove(seat, version, null);
      });
      return;
    }
    if (this.deadline?.version !== version) {
      const timeout = this.deps.timing.turnTimeoutMs ?? this.game.turnTimeoutMs(this.state);
      this.deadline = { version, at: Date.now() + timeout };
    }
    if (this.away.has(seat)) {
      this.setTimer(this.botDelay(), () => {
        this.botMove(seat, version, 'AWAY');
      });
      return;
    }
    this.setTimer(Math.max(this.deadline.at - Date.now(), 0), () => {
      this.botMove(seat, version, 'TIMEOUT');
    });
  }

  private botMove(seat: Seat, version: number, auto: AutoReason | null): void {
    void this.enqueue(async () => {
      if (this.stopped || version !== this.version) return;
      const legal = this.game.legalActions(this.state, seat);
      if (legal.length === 0) return;
      const player = this.seats.find((p) => p.seat === seat);
      const difficulty = auto === null ? (player?.difficulty ?? 'normal') : 'normal';
      // The bot gets what the seat's player would see, never the state (Standards §10).
      const view = this.game.viewFor(this.state, seat);
      const action = this.game.decideBot(view, legal, difficulty, this.deps.randomness.rng);
      const error = await this.step(seat, action, auto);
      if (error instanceof EngineError) {
        // A bot only picks legal moves; if it ever does not, the seat must not stall the table.
        this.deps.logger.error(
          { matchId: this.matchId, seat, reason: error.code },
          'Bot move refused',
        );
      }
    });
  }

  private dealNext(version: number): void {
    void this.enqueue(async () => {
      if (this.stopped || version !== this.version) return;
      if (this.game.status(this.state) !== 'BETWEEN_ROUNDS') return;
      const { state, events } = this.game.dealNext(this.state, this.deps.randomness);
      await this.commit(state, events);
    });
  }

  private botDelay(): number {
    const { botDelayMinMs: min, botDelayMaxMs: max } = this.deps.timing;
    return min + this.deps.randomness.rng.randomInt(max - min + 1);
  }

  private setTimer(ms: number, fire: () => void): void {
    this.timer = setTimeout(fire, ms);
    // A pending move must not keep the process alive on shutdown.
    this.timer.unref();
  }

  private clearTimer(): void {
    if (this.timer !== null) {
      clearTimeout(this.timer);
      this.timer = null;
    }
  }
}

function refusal(clientSeq: number, code: string, message: string): MatchErrorPayload {
  return { clientSeq, code, message };
}
