import { type Seat } from '../core/cards';
import { nextDealer, seatAfter } from '../core/deal';
import { EngineError } from '../core/errors';
import { type DealSource, type DeckReveal, fairDeal } from '../core/fair-deal';
import { type PerSeat, seatValue } from '../core/seats';
import { kingdomContracts, SEVEN_OF_HEARTS, type TrixContract } from './contracts';
import {
  applyTrixRound,
  createTrixRound,
  legalTrixRoundActions,
  type TrixAction,
  type TrixDouble,
  type TrixRoundEvent,
  type TrixRoundState,
  trixRoundViewFor,
  type TrixSeatView,
} from './round';
import { scoreTrixRound } from './scoring';

import type { FinalStanding, MatchStatus } from '../contract/game';
import type { TrixRuleConfig } from './config';

/** §3.1 — kingdoms in a match: every seat is king once. */
export const TRIX_KINGDOMS = 4;

/** A scored round, kept for the score sheet and for verifying its deal later. */
export interface TrixRoundRecord {
  /** 1-based round number. */
  readonly roundNumber: number;
  readonly dealer: Seat;
  readonly king: Seat;
  readonly contract: TrixContract;
  readonly doubles: readonly TrixDouble[];
  /** What each seat scored in this round (§4–§8). */
  readonly scores: PerSeat<number>;
  readonly reveal: DeckReveal;
}

/** What a match state and a seat's view of it have in common: nothing here is secret. */
interface PublicTrixMatch {
  readonly config: TrixRuleConfig;
  readonly status: MatchStatus;
  /** Number of the current (or last) round, 1-based. */
  readonly roundNumber: number;
  /** Number of the current (or last) kingdom, 1-based (§3.1). */
  readonly kingdom: number;
  /** Dealer of the current (or last) deal. */
  readonly dealer: Seat;
  /** §4 — cumulative score per seat. */
  readonly totals: PerSeat<number>;
  /** Every scored round, in order. */
  readonly history: readonly TrixRoundRecord[];
  /** §3.4 — final standings once the match has ended, else null. */
  readonly ranking: readonly FinalStanding[] | null;
}

/** The server's full state of a match. Holds every hand and the deck secret: never sent out. */
export interface TrixMatchState extends PublicTrixMatch {
  readonly round: TrixRoundState;
  readonly deal: DeckReveal;
}

/** What one seat may see of the match: no hand but its own, and no secret of a live deal. */
export interface TrixMatchView extends PublicTrixMatch {
  readonly commitment: string;
  readonly round: TrixSeatView;
}

/** Match-level events, on top of the round's. Like those, none of them contains a hand. */
export type TrixMatchEvent =
  | TrixRoundEvent
  | {
      readonly type: 'ROUND_STARTED';
      readonly roundNumber: number;
      readonly dealer: Seat;
      readonly king: Seat;
      readonly commitment: string;
    }
  | {
      readonly type: 'ROUND_SCORED';
      readonly roundNumber: number;
      readonly scores: PerSeat<number>;
      readonly totals: PerSeat<number>;
    }
  | ({ readonly type: 'DECK_REVEALED'; readonly roundNumber: number } & DeckReveal)
  | { readonly type: 'MATCH_ENDED'; readonly ranking: readonly FinalStanding[] };

export interface TrixMatchStep {
  readonly state: TrixMatchState;
  readonly events: readonly TrixMatchEvent[];
}

/** §2 — a fresh deal, committed to before anyone moves. `king` null: the 7♥ names them (§3.2). */
function openRound(
  match: Omit<TrixMatchState, 'round' | 'deal' | 'status'>,
  king: Seat | null,
  played: readonly TrixContract[],
  source: DealSource,
): TrixMatchStep {
  const { roundNumber, dealer, config } = match;
  const { hands, reveal: deal } = fairDeal(dealer, source);
  const seven = ([0, 1, 2, 3] as const).find((seat) =>
    seatValue(hands, seat).includes(SEVEN_OF_HEARTS),
  );
  const kingSeat = king ?? seven ?? dealer;
  const round = createTrixRound(dealer, kingSeat, played, hands, config);
  const events: TrixMatchEvent[] = [
    { type: 'ROUND_STARTED', roundNumber, dealer, king: kingSeat, commitment: deal.commitment },
  ];
  if (round.turn !== null) events.push({ type: 'TURN', seat: round.turn });
  return { state: Object.freeze({ ...match, status: 'IN_ROUND', round, deal }), events };
}

/** Starts a match: round 1 is dealt by `firstDealer`, and its 7♥ names the first king. */
export function createTrixMatch(
  config: TrixRuleConfig,
  source: DealSource,
  firstDealer: Seat,
): TrixMatchStep {
  return openRound(
    {
      config,
      roundNumber: 1,
      kingdom: 1,
      dealer: firstDealer,
      totals: [0, 0, 0, 0],
      history: [],
      ranking: null,
    },
    null,
    [],
    source,
  );
}

/** §3.2–§3.3 — after a round: the same king with one game fewer, or the next kingdom. */
function nextKingdom(match: TrixMatchState): {
  king: Seat;
  kingdom: number;
  played: readonly TrixContract[];
} {
  const { round } = match;
  const played = round.contract === null ? round.played : [...round.played, round.contract];
  if (played.length < kingdomContracts(match.config).length) {
    return { king: round.king, kingdom: match.kingdom, played };
  }
  return { king: seatAfter(round.king), kingdom: match.kingdom + 1, played: [] };
}

/** Deals the next round once the previous one ended. The dealer rotates every deal. */
export function dealNextTrixRound(match: TrixMatchState, source: DealSource): TrixMatchStep {
  if (match.status === 'ENDED') throw new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'IN_ROUND') {
    throw new EngineError('ROUND_IN_PROGRESS', 'The current round is not over');
  }
  const { king, kingdom, played } = nextKingdom(match);
  return openRound(
    { ...match, roundNumber: match.roundNumber + 1, kingdom, dealer: nextDealer(match.dealer) },
    king,
    played,
    source,
  );
}

/** §3.4 — standings, highest total first; tied totals share a place (GAME_RULES §7). */
export function rankTrixSeats(totals: PerSeat<number>): FinalStanding[] {
  const seats: Seat[] = [0, 1, 2, 3];
  return seats
    .map((seat) => {
      const total = seatValue(totals, seat);
      return { seat, total, place: 1 + seats.filter((s) => seatValue(totals, s) > total).length };
    })
    .sort((a, b) => a.place - b.place || a.seat - b.seat);
}

/** §3.4, §4 — scores a finished round, reveals its deal, and ends the match after the last one. */
function settleRound(
  match: TrixMatchState,
  round: TrixRoundState,
  events: TrixMatchEvent[],
): TrixMatchState {
  const { roundNumber, dealer, deal: reveal } = match;
  const contract = round.contract;
  const revealed: TrixMatchEvent = { type: 'DECK_REVEALED', roundNumber, ...reveal };
  if (contract === null) {
    events.push(revealed);
    return { ...match, status: 'BETWEEN_ROUNDS', round };
  }
  const scores = scoreTrixRound({
    contract,
    completedTricks: round.completedTricks,
    doubles: round.doubles,
    finished: round.finished,
  });
  const totals = match.totals.map(
    (total, seat) => total + (scores.at(seat) ?? 0),
  ) as unknown as PerSeat<number>;
  const record: TrixRoundRecord = {
    roundNumber,
    dealer,
    king: round.king,
    contract,
    doubles: round.doubles,
    scores,
    reveal,
  };
  events.push({ type: 'ROUND_SCORED', roundNumber, scores, totals }, revealed);
  const settled: TrixMatchState = {
    ...match,
    round,
    totals,
    history: [...match.history, record],
  };
  const last =
    match.kingdom === TRIX_KINGDOMS &&
    round.played.length + 1 === kingdomContracts(match.config).length;
  if (!last) return { ...settled, status: 'BETWEEN_ROUNDS' };
  const ranking = rankTrixSeats(totals);
  events.push({ type: 'MATCH_ENDED', ranking });
  return { ...settled, status: 'ENDED', ranking };
}

/** Applies one seat's move to the match. Pure; an illegal move is returned as an EngineError. */
export function applyTrixMatch(
  match: TrixMatchState,
  seat: Seat,
  action: TrixAction,
): TrixMatchStep | EngineError {
  if (match.status === 'ENDED') return new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'BETWEEN_ROUNDS') {
    return new EngineError('NO_ROUND_IN_PROGRESS', 'Wait for the next deal');
  }
  const step = applyTrixRound(match.round, seat, action);
  if (step instanceof EngineError) return step;
  const { state: round } = step;
  const events: TrixMatchEvent[] = [...step.events];
  const next = round.phase === 'ENDED' ? settleRound(match, round, events) : { ...match, round };
  return { state: Object.freeze(next), events };
}

/** Every move `seat` may make in the match right now. */
export function legalTrixActions(match: TrixMatchState, seat: Seat): TrixAction[] {
  return legalTrixRoundActions(match.round, seat);
}

/** The match as `seat` may see it, from an allow-list (Engineering Standards §10). */
export function trixMatchViewFor(match: TrixMatchState, seat: Seat): TrixMatchView {
  return {
    config: match.config,
    status: match.status,
    roundNumber: match.roundNumber,
    kingdom: match.kingdom,
    dealer: match.dealer,
    commitment: match.deal.commitment,
    totals: match.totals,
    history: match.history,
    ranking: match.ranking,
    round: trixRoundViewFor(match.round, seat),
  };
}
