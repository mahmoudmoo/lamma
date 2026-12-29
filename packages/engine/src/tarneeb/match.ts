import { type Seat } from '../core/cards';
import { nextDealer } from '../core/deal';
import { EngineError } from '../core/errors';
import { type DealSource, type DeckReveal, fairDeal } from '../core/fair-deal';
import {
  applyTarneebRound,
  createTarneebRound,
  legalTarneebRoundActions,
  type TarneebAction,
  type TarneebRoundEvent,
  type TarneebRoundState,
  tarneebRoundViewFor,
  type TarneebSeatView,
} from './round';
import { scoreTarneebRound, type TarneebRoundResult } from './scoring';
import { otherTeam, type PerTeam, teamOf, teamValue } from './teams';

import type { FinalStanding, MatchStatus } from '../contract/game';
import type { TarneebRuleConfig } from './config';

/** A scored round, kept for the score sheet and for verifying its deal later. */
export interface TarneebRoundRecord {
  /** 1-based round number (a redeal does not advance it, §3.6). */
  readonly roundNumber: number;
  readonly dealer: Seat;
  readonly result: TarneebRoundResult;
  /** TARNEEB_RULES §6 — what each team scored in this round. */
  readonly scores: PerTeam<number>;
  readonly reveal: DeckReveal;
}

/** What a match state and a seat's view of it have in common: nothing here is secret. */
interface PublicTarneebMatch {
  readonly config: TarneebRuleConfig;
  readonly status: MatchStatus;
  /** Number of the current (or last) round, 1-based. */
  readonly roundNumber: number;
  /** Dealer of the current (or last) deal. */
  readonly dealer: Seat;
  /** TARNEEB_RULES §6 — cumulative score per team. */
  readonly totals: PerTeam<number>;
  /** Every scored round, in order. */
  readonly history: readonly TarneebRoundRecord[];
  /** TARNEEB_RULES §7 — final standings once the match has ended, else null. */
  readonly ranking: readonly FinalStanding[] | null;
}

/** The server's full state of a match. Holds every hand and the deck secret: never sent out. */
export interface TarneebMatchState extends PublicTarneebMatch {
  /** The current (or last) round. Kept after it ends so the table can show the last trick. */
  readonly round: TarneebRoundState;
  /** Secret of the current (or last) deal, revealed when its round ends. */
  readonly deal: DeckReveal;
}

/** What one seat may see of the match: no hand but its own, and no secret of a live deal. */
export interface TarneebMatchView extends PublicTarneebMatch {
  /** §2 — the commitment of the current deal (public from the start). */
  readonly commitment: string;
  readonly round: TarneebSeatView;
}

/** Match-level events, on top of the round's. Like those, none of them contains a hand. */
export type TarneebMatchEvent =
  | TarneebRoundEvent
  | {
      readonly type: 'ROUND_STARTED';
      readonly roundNumber: number;
      readonly dealer: Seat;
      /** §2 — published before bidding. */
      readonly commitment: string;
    }
  | {
      readonly type: 'ROUND_SCORED';
      readonly roundNumber: number;
      readonly scores: PerTeam<number>;
      readonly totals: PerTeam<number>;
    }
  | ({ readonly type: 'DECK_REVEALED'; readonly roundNumber: number } & DeckReveal)
  | { readonly type: 'MATCH_ENDED'; readonly ranking: readonly FinalStanding[] };

export interface TarneebMatchStep {
  readonly state: TarneebMatchState;
  readonly events: readonly TarneebMatchEvent[];
}

/** TARNEEB_RULES §2 — a fresh deal, committed to before anyone bids. */
function openRound(
  match: Omit<TarneebMatchState, 'round' | 'deal' | 'status'>,
  source: DealSource,
): TarneebMatchStep {
  const { roundNumber, dealer, config } = match;
  const { hands, reveal: deal } = fairDeal(dealer, source);
  const round = createTarneebRound(dealer, hands, config);
  const events: TarneebMatchEvent[] = [
    { type: 'ROUND_STARTED', roundNumber, dealer, commitment: deal.commitment },
  ];
  if (round.turn !== null) events.push({ type: 'TURN', seat: round.turn });
  return { state: Object.freeze({ ...match, status: 'IN_ROUND', round, deal }), events };
}

/** Starts a match: round 1 is dealt by `firstDealer`. */
export function createTarneebMatch(
  config: TarneebRuleConfig,
  source: DealSource,
  firstDealer: Seat,
): TarneebMatchStep {
  return openRound(
    { config, roundNumber: 1, dealer: firstDealer, totals: [0, 0], history: [], ranking: null },
    source,
  );
}

/**
 * Deals the next round once the previous one ended or was redealt. TARNEEB_RULES §1: the dealer
 * rotates clockwise every deal; §3.6: a redeal is the same round again, by the next dealer.
 */
export function dealNextTarneebRound(
  match: TarneebMatchState,
  source: DealSource,
): TarneebMatchStep {
  if (match.status === 'ENDED') throw new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'IN_ROUND') {
    throw new EngineError('ROUND_IN_PROGRESS', 'The current round is not over');
  }
  const roundNumber = match.round.phase === 'REDEAL' ? match.roundNumber : match.roundNumber + 1;
  return openRound({ ...match, roundNumber, dealer: nextDealer(match.dealer) }, source);
}

/**
 * TARNEEB_RULES §7 — one row per seat, the winning team first. Partners share their team's total and
 * place, counted by seats as everywhere else (GAME_RULES §7): 1, 1, 3, 3.
 */
export function rankTarneebSeats(totals: PerTeam<number>): FinalStanding[] {
  const seats: Seat[] = [0, 1, 2, 3];
  return seats
    .map((seat) => {
      const total = teamValue(totals, teamOf(seat));
      return { seat, total, place: teamValue(totals, otherTeam(teamOf(seat))) > total ? 3 : 1 };
    })
    .sort((a, b) => a.place - b.place || a.seat - b.seat);
}

/** TARNEEB_RULES §6–§7 — scores a finished round, reveals its deal, and ends a won match. */
function settleRound(
  match: TarneebMatchState,
  round: TarneebRoundState,
  events: TarneebMatchEvent[],
): TarneebMatchState {
  const { roundNumber, dealer, config, deal: reveal } = match;
  const revealed: TarneebMatchEvent = { type: 'DECK_REVEALED', roundNumber, ...reveal };
  const { buyer, contract, teamTricks } = round;
  if (buyer === null || contract === null) {
    // §3.6 — all four passed: nobody scores. §2 — the voided deal is revealed too.
    events.push(revealed);
    return { ...match, status: 'BETWEEN_ROUNDS', round };
  }
  const result: TarneebRoundResult = { buyer, contract, teamTricks };
  const scores = scoreTarneebRound(result, config);
  const totals: PerTeam<number> = [match.totals[0] + scores[0], match.totals[1] + scores[1]];
  const history = [...match.history, { roundNumber, dealer, result, scores, reveal }];
  events.push({ type: 'ROUND_SCORED', roundNumber, scores, totals }, revealed);
  const settled = { ...match, round, totals, history };
  // §7 — only one team gains points in a round, so both can never reach the target together.
  if (Math.max(...totals) < config.targetScore) return { ...settled, status: 'BETWEEN_ROUNDS' };
  const ranking = rankTarneebSeats(totals);
  events.push({ type: 'MATCH_ENDED', ranking });
  return { ...settled, status: 'ENDED', ranking };
}

/**
 * Applies one seat's move to the match (TARNEEB_RULES §3–§7). Pure. An illegal move is returned as
 * an {@link EngineError}. The seat must come from the authenticated connection.
 */
export function applyTarneebMatch(
  match: TarneebMatchState,
  seat: Seat,
  action: TarneebAction,
): TarneebMatchStep | EngineError {
  if (match.status === 'ENDED') return new EngineError('MATCH_OVER', 'The match is over');
  if (match.status === 'BETWEEN_ROUNDS') {
    return new EngineError('NO_ROUND_IN_PROGRESS', 'Wait for the next deal');
  }
  const step = applyTarneebRound(match.round, seat, action);
  if (step instanceof EngineError) return step;
  const { state: round } = step;
  const events: TarneebMatchEvent[] = [...step.events];
  // A round nobody can move in is over: played out, or passed by all four.
  const next = round.turn === null ? settleRound(match, round, events) : { ...match, round };
  return { state: Object.freeze(next), events };
}

/** Every move `seat` may make in the match right now. */
export function legalTarneebActions(match: TarneebMatchState, seat: Seat): TarneebAction[] {
  return legalTarneebRoundActions(match.round, seat);
}

/**
 * The match as `seat` may see it (Engineering Standards §10), from an allow-list: the deck order and
 * salt of the live deal are left out (they appear only in `history`, after the reveal), and the
 * round carries only the viewer's own hand.
 */
export function tarneebMatchViewFor(match: TarneebMatchState, seat: Seat): TarneebMatchView {
  return {
    config: match.config,
    status: match.status,
    roundNumber: match.roundNumber,
    dealer: match.dealer,
    commitment: match.deal.commitment,
    totals: match.totals,
    history: match.history,
    ranking: match.ranking,
    round: tarneebRoundViewFor(match.round, seat),
  };
}
