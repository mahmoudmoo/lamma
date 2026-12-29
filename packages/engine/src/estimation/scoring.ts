import { isSeat, type Seat } from '../core/cards';
import { EngineError } from '../core/errors';
import { type PerSeat, seatValue } from '../core/seats';
import { type Balance, type RoundState, TRICKS_PER_ROUND } from './round';

import type { RuleConfig } from './config';

/** What one seat promised and took in a finished round — the only input scoring needs. */
export interface SeatResult {
  /** GAME_RULES §4 — the estimate; the Caller's is their call, a Dash Caller's is 0. */
  readonly estimate: number;
  /** Tricks taken. */
  readonly tricks: number;
  /** GAME_RULES §3.3 — declared a Dash Call. */
  readonly dashCall: boolean;
}

/** A finished round, reduced to what GAME_RULES §6 scores. */
export interface RoundResult {
  /** GAME_RULES §3.5 — the Caller. */
  readonly caller: Seat;
  /** GAME_RULES §4.5 — Over / Under (or `exact`, see {@link scoreRound}). */
  readonly balance: Balance;
  readonly seats: PerSeat<SeatResult>;
}

/** GAME_RULES §6 — the part a seat played in the round, which picks its scoring rows. */
export type ScoreRole = 'caller' | 'with' | 'dash' | 'dashCall' | 'estimator';

/** GAME_RULES §6 — one row of the scoring table. The sign of `points` says bonus or penalty. */
export type ScoreRowKind =
  'exact' | 'missed' | 'caller' | 'with' | 'dash' | 'dashCall' | 'onlyWinner' | 'onlyLoser';

/** One applied row: `points` already includes `multiplier` (2 on the Caller rows of a big call). */
export interface ScoreRow {
  readonly kind: ScoreRowKind;
  readonly points: number;
  readonly multiplier: number;
}

/** A seat's score for one round, row by row, so the UI can explain it. */
export interface SeatScore {
  readonly seat: Seat;
  readonly role: ScoreRole;
  readonly estimate: number;
  readonly tricks: number;
  /** Took exactly the number promised. */
  readonly made: boolean;
  readonly rows: readonly ScoreRow[];
  /** Sum of `rows[].points`. */
  readonly total: number;
}

const SEATS: PerSeat<Seat> = [0, 1, 2, 3];

function invalid(message: string): never {
  throw new EngineError('INVALID_ROUND_RESULT', message);
}

const isCount = (value: number): boolean =>
  Number.isInteger(value) && value >= 0 && value <= TRICKS_PER_ROUND;

/** Rejects a result no finished round can produce (a programming error, not a player move). */
function assertResult(result: RoundResult): void {
  if (!isSeat(result.caller)) invalid(`Not a seat: ${String(result.caller)}`);
  if (!['over', 'under', 'exact'].includes(result.balance))
    invalid(`Not a balance: ${result.balance}`);
  const seats = result.seats as readonly SeatResult[];
  if (seats.length !== SEATS.length) invalid(`Expected ${SEATS.length} seats`);
  for (const s of seats) {
    if (!isCount(s.estimate) || !isCount(s.tricks)) invalid('Estimates and tricks are 0–13');
    if (s.dashCall && s.estimate !== 0) invalid('A Dash Caller estimates 0 (§3.3)');
  }
  if (seats.reduce((sum, s) => sum + s.tricks, 0) !== TRICKS_PER_ROUND) {
    invalid(`Tricks must add up to ${TRICKS_PER_ROUND}`);
  }
  const caller = seatValue(result.seats, result.caller);
  if (caller.dashCall || caller.estimate < 1) invalid('The Caller called at least 1 trick');
}

function roleOf(result: RoundResult, seat: Seat): ScoreRole {
  const s = seatValue(result.seats, seat);
  if (seat === result.caller) return 'caller';
  if (s.dashCall) return 'dashCall';
  if (s.estimate === 0) return 'dash';
  // §4.2 — same number as the Caller.
  if (s.estimate === seatValue(result.seats, result.caller).estimate) return 'with';
  return 'estimator';
}

/**
 * GAME_RULES §6 — scores one finished round. Pure; every number comes from `config.scoring`, so a
 * room's house rules (LAM-68) change the result without touching this code.
 *
 * How the rows combine (documented in GAME_RULES §6, "How the rows combine"):
 * - A Dash Caller scores only the Dash Call row; a Dash scores only the Dash row (by Over/Under). Both
 *   replace the exact/missed row.
 * - Everyone else scores exact (`+ (base + e)`) or missed (`− |t − e|`), plus the Caller row for the
 *   Caller and the With row for a With.
 * - A big call multiplies the Caller's exact/missed row and Caller row.
 * - `exact` balance (total 13: when nobody estimates, e.g. three Dash Calls, or in a room that turned
 *   the risk rule off) is scored as Under: the total is not over 13, so a Dash scores the Under row.
 * - Only winner / only loser count all four seats, Dash and Dash Call included.
 */
export function scoreRound(result: RoundResult, config: RuleConfig): PerSeat<SeatScore> {
  assertResult(result);
  const points = config.scoring;
  const callTricks = seatValue(result.seats, result.caller).estimate;
  const bigCall = callTricks >= points.bigCallThreshold;
  const over = result.balance === 'over';

  const scores = SEATS.map((seat) => {
    const { estimate, tricks } = seatValue(result.seats, seat);
    const role = roleOf(result, seat);
    const made = tricks === estimate;
    const sign = made ? 1 : -1;
    const rows: ScoreRow[] = [];
    const add = (kind: ScoreRowKind, value: number, multiplier = 1): void => {
      rows.push({ kind, points: value * multiplier, multiplier });
    };
    if (role === 'dashCall') {
      add('dashCall', sign * points.dashCall);
    } else if (role === 'dash') {
      const value = made
        ? over
          ? points.dashMadeOver
          : points.dashMadeUnder
        : over
          ? points.dashMissedOver
          : points.dashMissedUnder;
      add('dash', sign * value);
    } else {
      const multiplier = role === 'caller' && bigCall ? points.bigCallMultiplier : 1;
      if (made) add('exact', points.exactBase + estimate, multiplier);
      else add('missed', -Math.abs(tricks - estimate), multiplier);
      if (role === 'caller') add('caller', sign * points.callerBonus, multiplier);
      if (role === 'with') add('with', sign * points.withBonus);
    }
    return { seat, role, estimate, tricks, made, rows };
  });

  const madeCount = scores.filter((s) => s.made).length;
  for (const score of scores) {
    if (madeCount === 1 && score.made) {
      score.rows.push({ kind: 'onlyWinner', points: points.onlyWinnerBonus, multiplier: 1 });
    }
    if (madeCount === SEATS.length - 1 && !score.made) {
      score.rows.push({ kind: 'onlyLoser', points: -points.onlyLoserPenalty, multiplier: 1 });
    }
  }
  return Object.freeze(
    scores.map((score) =>
      Object.freeze({
        ...score,
        rows: Object.freeze(score.rows.map((row) => Object.freeze(row))),
        total: score.rows.reduce((sum, row) => sum + row.points, 0),
      }),
    ),
  ) as unknown as PerSeat<SeatScore>;
}

/** The {@link RoundResult} of a round whose 13 tricks are played (phase `ENDED`). */
export function roundResult(state: RoundState): RoundResult {
  if (state.phase !== 'ENDED' || state.caller === null || state.balance === null) {
    throw new EngineError('WRONG_PHASE', `The round is not over (${state.phase})`);
  }
  return {
    caller: state.caller,
    balance: state.balance,
    seats: SEATS.map((seat) => {
      const status = seatValue(state.seats, seat);
      return {
        // Every seat has an estimate once play started (§4.1).
        estimate: status.estimate ?? 0,
        tricks: seatValue(state.tricksWon, seat),
        dashCall: status.dashCall,
      };
    }) as unknown as PerSeat<SeatResult>,
  };
}
