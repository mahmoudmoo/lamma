import { type Card, createDeck, isSeat, type Seat, SEAT_COUNT } from './cards';
import { commitDeck } from './commitment';
import { deal, nextDealer } from './deal';
import { EngineError } from './errors';
import {
  apply,
  createRound,
  legalActions,
  type PerSeat,
  type RoundAction,
  type RoundEvent,
  type RoundState,
  type SeatView,
  seatValue,
  viewFor,
} from './round';
import { roundResult, type RoundResult, scoreRound, type SeatScore } from './scoring';
import { shuffle } from './shuffle';

import type { RuleConfig } from './config';
import type { Rng } from './rng';

/**
 * Where a match is:
 * - `IN_ROUND` — a round is being called, estimated or played;
 * - `BETWEEN_ROUNDS` — the last round ended (or was redealt, §3.6); the server shows the result, then
 *   calls {@link dealNextRound};
 * - `ENDED` — the last round is scored and {@link MatchState.ranking} is final (§7).
 */
export type MatchStatus = 'IN_ROUND' | 'BETWEEN_ROUNDS' | 'ENDED';

/**
 * GAME_RULES §2 — a deal's secret: the deck order and salt behind the published commitment.
 * Server-only until the round ends; then it is revealed as is (§2.4).
 */
export interface DeckReveal {
  readonly commitment: string;
  readonly deckOrder: readonly Card[];
  readonly salt: string;
}

/** A scored round, kept for the score sheet and for verifying its deal later. */
export interface RoundRecord {
  /** 1-based round number (a redeal does not advance it, §3.6). */
  readonly roundNumber: number;
  readonly dealer: Seat;
  readonly result: RoundResult;
  readonly scores: PerSeat<SeatScore>;
  readonly reveal: DeckReveal;
}

/** GAME_RULES §7 — a seat's place: tied totals share the place (1, 1, 3, 4). */
export interface Standing {
  readonly seat: Seat;
  readonly total: number;
  readonly place: number;
}

/** The server's full state of a match. Holds every hand and the deck secret: never sent to a client. */
export interface MatchState {
  /** The house rules of this match (per room, LAM-68); every rule and score reads from here. */
  readonly config: RuleConfig;
  readonly status: MatchStatus;
  /** Number of the current (or last) round, 1-based. */
  readonly roundNumber: number;
  /** Dealer of the current (or last) deal. */
  readonly dealer: Seat;
  /** Redeals so far for the current round number (§3.6). */
  readonly redeals: number;
  /** The current (or last) round. Kept after it ends so the table can show the last trick. */
  readonly round: RoundState;
  /** Secret of the current (or last) deal. Revealed in {@link RoundRecord.reveal} when it ends. */
  readonly deal: DeckReveal;
  /** GAME_RULES §6 — cumulative score per seat. */
  readonly totals: PerSeat<number>;
  /** Every scored round, in order. */
  readonly history: readonly RoundRecord[];
  /** GAME_RULES §7 — final standings once the match has ended, else null. */
  readonly ranking: readonly Standing[] | null;
}

/** Randomness a new deal needs. Production: `CryptoRng` and the default `crypto.randomBytes` salt. */
export interface DealSource {
  readonly rng: Rng;
  /** Salt bytes for the commitment (§2.2); `crypto.randomBytes` when omitted. */
  readonly saltSource?: (size: number) => Uint8Array;
}

/** Match-level events, on top of the round's. Like round events, none of them contains a hand. */
export type MatchEvent =
  | RoundEvent
  | {
      readonly type: 'ROUND_STARTED';
      readonly roundNumber: number;
      readonly dealer: Seat;
      /** §2.2 — published before bidding. */
      readonly commitment: string;
    }
  | {
      readonly type: 'ROUND_SCORED';
      readonly roundNumber: number;
      readonly scores: PerSeat<SeatScore>;
      readonly totals: PerSeat<number>;
    }
  | ({ readonly type: 'DECK_REVEALED'; readonly roundNumber: number } & DeckReveal)
  | { readonly type: 'MATCH_ENDED'; readonly ranking: readonly Standing[] };

export interface MatchApplyResult {
  readonly state: MatchState;
  readonly events: readonly MatchEvent[];
}

/** What one seat may see of the match: no hands but its own, and no deck secret of a live deal. */
export interface MatchView {
  readonly config: RuleConfig;
  readonly status: MatchStatus;
  readonly roundNumber: number;
  readonly dealer: Seat;
  /** §2.2 — the commitment of the current deal (public from the start). */
  readonly commitment: string;
  readonly totals: PerSeat<number>;
  readonly history: readonly RoundRecord[];
  readonly ranking: readonly Standing[] | null;
  readonly round: SeatView;
}

function assertSeat(seat: Seat): void {
  if (!isSeat(seat)) {
    throw new EngineError('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);
  }
}

/**
 * GAME_RULES §2 — shuffles with the injected RNG, commits before anyone bids, deals 13 each and
 * opens the call phase.
 */
function newDeal(
  config: RuleConfig,
  dealer: Seat,
  source: DealSource,
): { round: RoundState; deal: DeckReveal } {
  const deckOrder = shuffle(createDeck(), source.rng);
  const { commitment, salt } = commitDeck(deckOrder, source.saltSource);
  const round = createRound(dealer, deal(deckOrder, dealer), config);
  return { round, deal: Object.freeze({ commitment, deckOrder: Object.freeze(deckOrder), salt }) };
}

function started(state: MatchState): MatchApplyResult {
  const events: MatchEvent[] = [
    {
      type: 'ROUND_STARTED',
      roundNumber: state.roundNumber,
      dealer: state.dealer,
      commitment: state.deal.commitment,
    },
  ];
  if (state.round.turn !== null) events.push({ type: 'TURN', seat: state.round.turn });
  return { state, events };
}

/**
 * Starts a match (GAME_RULES §1): round 1 is dealt by `firstDealer`. `config` should come from
 * `resolveRuleConfig`, so a bad room setting fails here rather than mid-round.
 */
export function createMatch(
  config: RuleConfig,
  source: DealSource,
  firstDealer: Seat = 0,
): MatchApplyResult {
  assertSeat(firstDealer);
  const { round, deal: secret } = newDeal(config, firstDealer, source);
  return started(
    Object.freeze({
      config,
      status: 'IN_ROUND',
      roundNumber: 1,
      dealer: firstDealer,
      redeals: 0,
      round,
      deal: secret,
      totals: Object.freeze([0, 0, 0, 0]) as unknown as PerSeat<number>,
      history: Object.freeze([]),
      ranking: null,
    }),
  );
}

/**
 * Deals the next round once the previous one ended or was redealt. GAME_RULES §1: the dealer rotates
 * clockwise every deal; §3.6: after a redeal the round number stays the same.
 */
export function dealNextRound(match: MatchState, source: DealSource): MatchApplyResult {
  if (match.status === 'ENDED') throw new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'IN_ROUND') {
    throw new EngineError('ROUND_IN_PROGRESS', 'The current round is not over');
  }
  const redealt = match.round.phase === 'REDEAL';
  const dealer = nextDealer(match.dealer);
  const { round, deal: secret } = newDeal(match.config, dealer, source);
  return started(
    Object.freeze({
      ...match,
      status: 'IN_ROUND',
      roundNumber: redealt ? match.roundNumber : match.roundNumber + 1,
      dealer,
      redeals: redealt ? match.redeals + 1 : 0,
      round,
      deal: secret,
    }),
  );
}

/**
 * GAME_RULES §7 — standings, highest total first. Tied totals share a place (standard competition
 * ranking: 1, 1, 3, 4); inside a tie seats are listed in seat order so the output is stable.
 */
export function rankSeats(totals: PerSeat<number>): Standing[] {
  const seats: Seat[] = [0, 1, 2, 3];
  return seats
    .map((seat) => ({ seat, total: seatValue(totals, seat) }))
    .sort((a, b) => b.total - a.total || a.seat - b.seat)
    .map(({ seat, total }) => ({
      seat,
      total,
      place: 1 + seats.filter((s) => seatValue(totals, s) > total).length,
    }));
}

/** GAME_RULES §6–§7 — scores a finished round, reveals its deal, and ends the match after N rounds. */
function settleRound(match: MatchState, round: RoundState, events: MatchEvent[]): MatchState {
  const reveal = match.deal;
  const revealed: MatchEvent = { type: 'DECK_REVEALED', roundNumber: match.roundNumber, ...reveal };
  if (round.phase === 'REDEAL') {
    // §2.4 — the voided deal is revealed too, so every deal the server committed to is checkable.
    events.push(revealed);
    return { ...match, status: 'BETWEEN_ROUNDS', round };
  }
  const result = roundResult(round);
  const scores = scoreRound(result, match.config);
  const totals = match.totals.map(
    (total, seat) => total + seatValue(scores, seat as Seat).total,
  ) as unknown as PerSeat<number>;
  const record: RoundRecord = {
    roundNumber: match.roundNumber,
    dealer: match.dealer,
    result,
    scores,
    reveal,
  };
  const history = [...match.history, record];
  events.push({ type: 'ROUND_SCORED', roundNumber: match.roundNumber, scores, totals }, revealed);
  if (history.length < match.config.rounds) {
    return { ...match, status: 'BETWEEN_ROUNDS', round, totals, history };
  }
  const ranking = rankSeats(totals);
  events.push({ type: 'MATCH_ENDED', ranking });
  return { ...match, status: 'ENDED', round, totals, history, ranking };
}

/**
 * Applies one seat's move to the match (GAME_RULES §3–§7): the round rules decide whether it is
 * legal; when the round ends it is scored and its deal revealed. Pure. Illegal moves are returned as
 * an {@link EngineError}, like {@link apply}. The seat must come from the authenticated connection.
 */
export function applyMatch(
  match: MatchState,
  seat: Seat,
  action: RoundAction,
): MatchApplyResult | EngineError {
  if (match.status === 'ENDED') return new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'BETWEEN_ROUNDS') {
    return new EngineError('NO_ROUND_IN_PROGRESS', 'Wait for the next deal');
  }
  const outcome = apply(match.round, seat, action);
  if (outcome instanceof EngineError) return outcome;
  const events: MatchEvent[] = [...outcome.events];
  const { state: round } = outcome;
  const next =
    round.phase === 'ENDED' || round.phase === 'REDEAL'
      ? settleRound(match, round, events)
      : { ...match, round };
  return { state: Object.freeze(next), events };
}

/** Every move `seat` may make in the match right now (see {@link legalActions}). */
export function legalMatchActions(match: MatchState, seat: Seat): RoundAction[] {
  return match.status === 'IN_ROUND' ? legalActions(match.round, seat) : [];
}

/**
 * The match as `seat` may see it (Engineering Standards §10): built from an allow-list — the deck
 * order and salt of the live deal are left out (they appear only in `history` after the reveal),
 * and the round goes through {@link viewFor}, which carries only the viewer's own hand.
 */
export function matchViewFor(match: MatchState, seat: Seat): MatchView {
  return {
    config: match.config,
    status: match.status,
    roundNumber: match.roundNumber,
    dealer: match.dealer,
    commitment: match.deal.commitment,
    totals: match.totals,
    history: match.history,
    ranking: match.ranking,
    round: viewFor(match.round, seat),
  };
}
