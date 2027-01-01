import type { Seat } from '../core/cards';
import type { EngineError } from '../core/errors';
import type { DealSource } from '../core/fair-deal';
import type { Rng } from '../core/rng';

/** The card games Lamma can play. Each has its own rules file in `docs/`. */
export type GameType = 'ESTIMATION' | 'TARNEEB' | 'TRIX';

/**
 * Where a match is, in any game:
 * - `IN_ROUND` — a round is being played (whatever its phases are);
 * - `BETWEEN_ROUNDS` — the last round ended (or was redealt); the server shows the result, then
 *   calls {@link GameDefinition.dealNext};
 * - `ENDED` — the match is over and {@link GameDefinition.finalStandings} is final.
 */
export type MatchStatus = 'IN_ROUND' | 'BETWEEN_ROUNDS' | 'ENDED';

/** How hard a bot plays. `easy` sometimes plays a random legal card, never a random call (LAM-57). */
export type BotDifficulty = 'easy' | 'normal';

/** A move of some game. Only its `type` is common; the game that receives it checks the rest. */
export interface GameAction {
  readonly type: string;
}

/** Something that happened, sent to every seat as is: an event must never contain a hand. */
export interface GameEvent {
  readonly type: string;
}

/**
 * What every game's seat view has in common (`match:view` promises it to the app). A game adds its
 * own public state next to these; nothing here says how it is played or scored.
 */
export interface GameView {
  readonly status: MatchStatus;
  /** 1-based. */
  readonly roundNumber: number;
  /** The commitment of the current deal, public before anyone moves (GAME_RULES §2.2). */
  readonly commitment: string;
  readonly round: {
    readonly seat: Seat;
    readonly turn: Seat | null;
    /** The viewer's own cards, and no other seat's. */
    readonly hand: readonly number[];
  };
}

/** The next state and what happened on the way to it, in order. */
export interface GameStep<TState, TEvent extends GameEvent = GameEvent> {
  readonly state: TState;
  readonly events: readonly TEvent[];
}

/** One seat's final place. Tied seats share a place, and so do partners in a team game. */
export interface FinalStanding {
  readonly seat: Seat;
  /** The score the seat is ranked by: its own, or its team's. */
  readonly total: number;
  readonly place: number;
}

/** How a match ended. */
export interface FinalStandings {
  /** One total per side that scores: four seats in Estimation, two teams in a partnership game. */
  readonly totals: readonly number[];
  /** Always one row per seat, best place first, so history can show any player their place. */
  readonly ranking: readonly FinalStanding[];
}

/**
 * What a step adds to the match's permanent round-by-round log: the commitment when a round is
 * dealt, the deck and salt once revealed, and the score sheet once scored. Only `scores` is common
 * to every game; a game leaves out what it does not have (no call, no estimates, no tricks). The
 * fields are opaque JSON to the server.
 */
export type RoundLogEntry =
  | {
      readonly kind: 'start';
      readonly number: number;
      readonly dealer: Seat;
      readonly commitment: string;
    }
  | {
      readonly kind: 'reveal';
      readonly number: number;
      readonly deckOrder: readonly number[];
      readonly salt: string;
    }
  | {
      readonly kind: 'score';
      readonly number: number;
      readonly scores: unknown;
      readonly call?: unknown;
      readonly estimates?: unknown;
      readonly tricks?: unknown;
    };

/**
 * One card game, as the server sees it: everything a live match needs and nothing about how the
 * game is played, so the runtime that drives Estimation drives any other game unchanged. A game may
 * have no tricks, no trump and no caller, and may score by team.
 *
 * Every function is pure: same input, same output, the state is never mutated.
 *
 * Types: a game is written against its own types and stored in the registry as a plain
 * `GameDefinition`, where they are erased. The server must therefore only hand a state (or view)
 * back to the game that made it. Whatever comes from outside, an action, a config or a snapshot, is
 * checked by the game at run time and never trusted because of its type.
 */
export interface GameDefinition<
  TConfig = unknown,
  TState = unknown,
  TAction extends GameAction = GameAction,
  TEvent extends GameEvent = GameEvent,
  TView extends GameView = GameView,
> {
  readonly type: GameType;

  /** Deals round 1. @throws EngineError `INVALID_RULE_CONFIG` for house rules the game can't play. */
  start(config: TConfig, source: DealSource, firstDealer: Seat): GameStep<TState, TEvent>;

  /**
   * One seat's move. An illegal or malformed move (also another game's) is returned as an
   * {@link EngineError}, not thrown, and leaves the state as it was. The seat must come from the
   * authenticated connection, never from the payload.
   */
  apply(state: TState, seat: Seat, action: TAction): GameStep<TState, TEvent> | EngineError;

  /** Every move `seat` may make now; empty when it is not their turn. Always agrees with `apply`. */
  legalActions(state: TState, seat: Seat): readonly TAction[];

  /**
   * The match as `seat` may see it. Threat: the state holds every hand and the deck, so the view is
   * built from an allow-list and never contains another seat's cards, a partner's included, or the
   * deck and salt of a deal that is still being played (Engineering Standards §10).
   */
  viewFor(state: TState, seat: Seat): TView;

  /** Deals the next round. @throws EngineError unless the status is `BETWEEN_ROUNDS`. */
  dealNext(state: TState, source: DealSource): GameStep<TState, TEvent>;

  status(state: TState): MatchStatus;

  /** The seat to move, or null when nobody is (between rounds, or after the end). */
  turn(state: TState): Seat | null;

  /** How long the seat to move has before its bot moves for it, in milliseconds. */
  turnTimeoutMs(state: TState): number;

  /**
   * A bot's move for the seat `view` belongs to; always one of `legal`, which must not be empty. It
   * gets the view and not the state, so a bot cannot know more than a player in its seat would.
   */
  decideBot(view: TView, legal: readonly TAction[], difficulty: BotDifficulty, rng: Rng): TAction;

  /** The state as plain JSON, with the game's own format version. Holds secrets: server-only. */
  toSnapshot(state: TState): unknown;

  /**
   * Restores a snapshot, also one saved by an earlier release.
   * @throws EngineError `INVALID_SNAPSHOT` when it is corrupted, or not this game's.
   */
  fromSnapshot(snapshot: unknown): TState;

  /** @throws EngineError `MATCH_NOT_OVER` before the match has ended. */
  finalStandings(state: TState): FinalStandings;

  /** What the step that led to `state` with `events` adds to the match's round log. */
  roundLog(state: TState, events: readonly TEvent[]): RoundLogEntry[];
}
