import {
  assertFullDeck,
  type Card,
  type Hand,
  HAND_SIZE,
  isCard,
  isSeat,
  type Seat,
  SEAT_COUNT,
  type Suit,
  SUITS,
} from '../core/cards';
import { type Hands, nextDealer, seatAfter } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type PerSeat, seatValue } from '../core/seats';
import { deepFreeze } from '../core/snapshot';
import { type CompletedTrick, playableCards, type TrickPlay, trickWinner } from '../core/trick';
import {
  beatsTarneebBid,
  isTarneebTrump,
  isUnbeatableBid,
  MAX_TARNEEB_BID,
  type TarneebBid,
} from './bidding';
import { addToTeam, type PerTeam, type Team, teamOf } from './teams';

import type { TarneebRuleConfig } from './config';

/**
 * The phases of a round (TARNEEB_RULES §3–§5). `REDEAL` (§3.6: all four passed) and `ENDED` (§5.5:
 * 13 tricks played) are terminal.
 */
export type TarneebPhase = 'BIDDING' | 'PLAYING' | 'REDEAL' | 'ENDED';

/** A move a seat can make. */
export type TarneebAction =
  | { readonly type: 'PASS' }
  | { readonly type: 'BID'; readonly tricks: number; readonly trump: Suit }
  | { readonly type: 'PLAY_CARD'; readonly card: Card };

/** What everyone at the table knows about one seat's bidding. */
export interface TarneebSeatStatus {
  /** §3.4 — passing is final for the round. */
  readonly passed: boolean;
  /** The seat's latest bid, if any. */
  readonly lastBid: TarneebBid | null;
}

/** §3.2 — the highest bid so far and who made it. */
export interface HighestTarneebBid extends TarneebBid {
  readonly seat: Seat;
}

/**
 * Everything about a round that every seat may see. Deliberately has no hands: a seat's view is
 * built from this plus the viewer's own hand, so nobody else's cards, a partner's included, can
 * leak through it.
 */
export interface PublicTarneebRound {
  readonly config: TarneebRuleConfig;
  readonly dealer: Seat;
  readonly phase: TarneebPhase;
  /** Whose move it is. */
  readonly turn: Seat | null;
  readonly seats: PerSeat<TarneebSeatStatus>;
  readonly highestBid: HighestTarneebBid | null;
  /** §3.5 — the highest bidder, once bidding is over. */
  readonly buyer: Seat | null;
  /** §3.5, §4.1 — the Buyer's number and the round's trump, once bidding is over. */
  readonly contract: TarneebBid | null;
  readonly handSizes: PerSeat<number>;
  /** §5 — the cards on the table in the trick being played, in play order. */
  readonly currentTrick: readonly TrickPlay[];
  /** §5 — every finished trick, in order. Played cards are public. */
  readonly completedTricks: readonly CompletedTrick[];
  /** §5.4 — tricks taken so far by each team. */
  readonly teamTricks: PerTeam<number>;
}

/** The server's full state of a round: public info plus every hand. Never sent to a client. */
export interface TarneebRoundState extends PublicTarneebRound {
  readonly hands: Hands;
}

/** What one seat may see: its own hand and the public state. No other hands, by type. */
export interface TarneebSeatView extends PublicTarneebRound {
  readonly seat: Seat;
  readonly hand: Hand;
}

/** What changed after a move; every event is public (no hidden cards). */
export type TarneebRoundEvent =
  | { readonly type: 'PASSED'; readonly seat: Seat }
  | {
      readonly type: 'BID_MADE';
      readonly seat: Seat;
      readonly tricks: number;
      readonly trump: Suit;
    }
  | {
      readonly type: 'BUYER_DECIDED';
      readonly seat: Seat;
      readonly tricks: number;
      readonly trump: Suit;
    }
  | { readonly type: 'REDEAL'; readonly nextDealer: Seat }
  | { readonly type: 'CARD_PLAYED'; readonly seat: Seat; readonly card: Card }
  | {
      readonly type: 'TRICK_WON';
      readonly seat: Seat;
      readonly team: Team;
      /** 1-based number of the trick in the round. */
      readonly trick: number;
      readonly plays: readonly TrickPlay[];
    }
  | { readonly type: 'ROUND_ENDED'; readonly teamTricks: PerTeam<number> }
  | { readonly type: 'PHASE_CHANGED'; readonly phase: TarneebPhase }
  | { readonly type: 'TURN'; readonly seat: Seat };

/** A successful move: the next state and what happened, in order. */
export interface TarneebRoundStep {
  readonly state: TarneebRoundState;
  readonly events: readonly TarneebRoundEvent[];
}

const SEATS: PerSeat<Seat> = [0, 1, 2, 3];
const NO_BID: TarneebSeatStatus = { passed: false, lastBid: null };

function fail(code: EngineErrorCode, message: string): EngineError {
  return new EngineError(code, message);
}

const badSeat = (seat: unknown): EngineError =>
  fail('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);

/** `values` with the value of `seat` replaced. */
function withSeat<T>(values: PerSeat<T>, seat: Seat, value: T): PerSeat<T> {
  return SEATS.map((s) => (s === seat ? value : seatValue(values, s))) as unknown as PerSeat<T>;
}

/**
 * Opens the bidding of a freshly dealt round (TARNEEB_RULES §3.1): the player after the dealer acts
 * first. Throws on bad input (a programming error, not a player's move).
 */
export function createTarneebRound(
  dealer: Seat,
  hands: Hands,
  config: TarneebRuleConfig,
): TarneebRoundState {
  if (!isSeat(dealer)) throw badSeat(dealer);
  if (hands.some((hand) => hand.length !== HAND_SIZE)) {
    throw fail('INVALID_DECK', `Every hand needs ${HAND_SIZE} cards`);
  }
  assertFullDeck(hands.flat());
  return deepFreeze({
    config,
    dealer,
    phase: 'BIDDING',
    turn: seatAfter(dealer),
    seats: [NO_BID, NO_BID, NO_BID, NO_BID],
    highestBid: null,
    buyer: null,
    contract: null,
    handSizes: [HAND_SIZE, HAND_SIZE, HAND_SIZE, HAND_SIZE],
    currentTrick: [],
    completedTricks: [],
    teamTricks: [0, 0],
    hands,
  });
}

/** Rejects payloads no client could legally send, whatever the state of the round. */
function shapeError(action: TarneebAction): EngineError | null {
  const candidate = action as {
    type?: unknown;
    tricks?: unknown;
    trump?: unknown;
    card?: unknown;
  } | null;
  switch (candidate?.type) {
    case 'PASS':
      return null;
    case 'BID':
      // §3.1, §4.2 — a bid names its trump, one of the four suits.
      return Number.isInteger(candidate.tricks) &&
        (candidate.tricks as number) <= MAX_TARNEEB_BID &&
        isTarneebTrump(candidate.trump)
        ? null
        : fail('INVALID_ACTION', `A bid needs whole tricks ≤ ${MAX_TARNEEB_BID} and a trump suit`);
    case 'PLAY_CARD':
      return isCard(candidate.card) ? null : fail('INVALID_ACTION', 'Play a card id (0–51)');
    default:
      return fail('INVALID_ACTION', `Unknown action: ${String(candidate?.type)}`);
  }
}

/** §3.1–§3.2 — why `bid` is not legal right now, or null when it is. */
function bidError(state: TarneebRoundState, bid: TarneebBid): EngineError | null {
  if (bid.tricks < state.config.minBid) {
    return fail('BID_TOO_LOW', `The minimum bid is ${state.config.minBid}`);
  }
  if (!beatsTarneebBid(bid, state.highestBid)) {
    return fail('BID_NOT_HIGHER', 'Bid more tricks, or the same number with a higher suit');
  }
  return null;
}

function applyBidding(
  state: TarneebRoundState,
  seat: Seat,
  action: TarneebAction,
): TarneebRoundStep | EngineError {
  if (action.type === 'PLAY_CARD') return fail('WRONG_PHASE', 'Play starts after the bidding');
  const status = seatValue(state.seats, seat);
  // §3.4 — passing is final for the round.
  if (status.passed) return fail('ALREADY_PASSED', 'You passed: you are out of this bidding');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  if (action.type === 'PASS') {
    const seats = withSeat(state.seats, seat, { ...status, passed: true });
    return advanceBidding({ ...state, seats }, seat, [{ type: 'PASSED', seat }]);
  }
  const bid: TarneebBid = { tricks: action.tricks, trump: action.trump };
  // §3.3 — whose bid it beats does not matter, so a partner may be outbid.
  const error = bidError(state, bid);
  if (error) return error;
  const seats = withSeat(state.seats, seat, { ...status, lastBid: bid });
  return advanceBidding({ ...state, seats, highestBid: { seat, ...bid } }, seat, [
    { type: 'BID_MADE', seat, ...bid },
  ]);
}

/** §3.4–§3.6 — ends the bidding or hands the turn to the next seat still in it. */
function advanceBidding(
  state: TarneebRoundState,
  lastSeat: Seat,
  events: TarneebRoundEvent[],
): TarneebRoundStep {
  const active = SEATS.filter((s) => !seatValue(state.seats, s).passed);
  const { highestBid } = state;
  // §3.4 — the other three have passed, or nothing can beat the bid.
  if (highestBid !== null && (active.length === 1 || isUnbeatableBid(highestBid))) {
    return startPlay(state, highestBid, events);
  }
  // §3.6 — all four passed: the next dealer deals again.
  if (active.length === 0) {
    events.push(
      { type: 'REDEAL', nextDealer: nextDealer(state.dealer) },
      { type: 'PHASE_CHANGED', phase: 'REDEAL' },
    );
    return { state: deepFreeze({ ...state, phase: 'REDEAL', turn: null }), events };
  }
  // §1, §3.1 — clockwise, skipping seats that passed. `active` is never empty here.
  let turn = seatAfter(lastSeat);
  while (seatValue(state.seats, turn).passed) turn = seatAfter(turn);
  events.push({ type: 'TURN', seat: turn });
  return { state: deepFreeze({ ...state, turn }), events };
}

/** §3.5, §4.1, §5.1 — the highest bidder buys, their suit is the trump, and they lead. */
function startPlay(
  state: TarneebRoundState,
  { seat: buyer, tricks, trump }: HighestTarneebBid,
  events: TarneebRoundEvent[],
): TarneebRoundStep {
  events.push(
    { type: 'BUYER_DECIDED', seat: buyer, tricks, trump },
    { type: 'PHASE_CHANGED', phase: 'PLAYING' },
    { type: 'TURN', seat: buyer },
  );
  return {
    state: deepFreeze({
      ...state,
      phase: 'PLAYING',
      turn: buyer,
      buyer,
      contract: { tricks, trump },
    }),
    events,
  };
}

function applyPlaying(
  state: TarneebRoundState,
  contract: TarneebBid,
  seat: Seat,
  action: TarneebAction,
): TarneebRoundStep | EngineError {
  if (action.type !== 'PLAY_CARD') return fail('WRONG_PHASE', 'Bidding is over: play a card');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn to play');
  const { card } = action;
  const hand = seatValue(state.hands, seat);
  if (!hand.includes(card)) return fail('CARD_NOT_IN_HAND', 'That card is not in your hand');
  // §5.1–§5.2 — any card when leading; otherwise follow the led suit when possible.
  if (!playableCards(hand, state.currentTrick).includes(card)) {
    return fail('MUST_FOLLOW_SUIT', 'You must follow the led suit');
  }
  const left = hand.filter((c) => c !== card);
  const next: TarneebRoundState = {
    ...state,
    hands: withSeat(state.hands, seat, left),
    handSizes: withSeat(state.handSizes, seat, left.length),
    currentTrick: [...state.currentTrick, { seat, card }],
  };
  const events: TarneebRoundEvent[] = [{ type: 'CARD_PLAYED', seat, card }];
  if (next.currentTrick.length === SEAT_COUNT) return finishTrick(next, contract, events);
  const turn = seatAfter(seat);
  events.push({ type: 'TURN', seat: turn });
  return { state: deepFreeze({ ...next, turn }), events };
}

/** §5.1, §5.3–§5.5 — settles a full trick; its winner leads the next, until all 13 are played. */
function finishTrick(
  state: TarneebRoundState,
  { trump }: TarneebBid,
  events: TarneebRoundEvent[],
): TarneebRoundStep {
  const plays = state.currentTrick;
  const winner = trickWinner(plays, trump);
  const team = teamOf(winner);
  const completedTricks = [...state.completedTricks, { plays, winner }];
  const teamTricks = addToTeam(state.teamTricks, team, 1);
  events.push({ type: 'TRICK_WON', seat: winner, team, trick: completedTricks.length, plays });
  const next: TarneebRoundState = { ...state, currentTrick: [], completedTricks, teamTricks };
  if (completedTricks.length === HAND_SIZE) {
    events.push({ type: 'ROUND_ENDED', teamTricks }, { type: 'PHASE_CHANGED', phase: 'ENDED' });
    return { state: deepFreeze({ ...next, phase: 'ENDED', turn: null }), events };
  }
  events.push({ type: 'TURN', seat: winner });
  return { state: deepFreeze({ ...next, turn: winner }), events };
}

/**
 * Applies one seat's move to the round (TARNEEB_RULES §3–§5). Pure: returns the next state and the
 * public events, or an {@link EngineError} saying why the move is illegal (the state is untouched).
 * The seat must come from the authenticated connection, never from the payload.
 */
export function applyTarneebRound(
  state: TarneebRoundState,
  seat: Seat,
  action: TarneebAction,
): TarneebRoundStep | EngineError {
  if (!isSeat(seat)) return badSeat(seat);
  const error = shapeError(action);
  if (error) return error;
  if (state.phase === 'BIDDING') return applyBidding(state, seat, action);
  if (state.phase === 'PLAYING' && state.contract !== null) {
    return applyPlaying(state, state.contract, seat, action);
  }
  return fail('WRONG_PHASE', `The round is over (${state.phase})`);
}

/**
 * Every move `seat` may make right now. Always agrees with {@link applyTarneebRound}. Bids are
 * listed by number, then suit low → high.
 */
export function legalTarneebRoundActions(state: TarneebRoundState, seat: Seat): TarneebAction[] {
  if (!isSeat(seat) || state.turn !== seat) return [];
  if (state.phase === 'PLAYING') {
    return playableCards(seatValue(state.hands, seat), state.currentTrick).map((card) => ({
      type: 'PLAY_CARD',
      card,
    }));
  }
  const actions: TarneebAction[] = [{ type: 'PASS' }];
  for (let { minBid: tricks } = state.config; tricks <= MAX_TARNEEB_BID; tricks++) {
    for (const trump of SUITS) {
      if (bidError(state, { tricks, trump }) === null) actions.push({ type: 'BID', tricks, trump });
    }
  }
  return actions;
}

/**
 * The round as `seat` may see it: its own hand plus public information (TARNEEB_RULES §2,
 * Engineering Standards §10). Threat: a partner's hand is as secret as an opponent's. The view is
 * built field by field from an allow-list, so a field added to {@link TarneebRoundState} later is
 * not leaked by accident.
 */
export function tarneebRoundViewFor(state: TarneebRoundState, seat: Seat): TarneebSeatView {
  if (!isSeat(seat)) throw badSeat(seat);
  return {
    seat,
    hand: seatValue(state.hands, seat),
    config: state.config,
    dealer: state.dealer,
    phase: state.phase,
    turn: state.turn,
    seats: state.seats,
    highestBid: state.highestBid,
    buyer: state.buyer,
    contract: state.contract,
    handSizes: state.handSizes,
    currentTrick: state.currentTrick,
    completedTricks: state.completedTricks,
    teamTricks: state.teamTricks,
  };
}
