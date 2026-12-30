import {
  assertFullDeck,
  type Card,
  type Hand,
  HAND_SIZE,
  isCard,
  isSeat,
  type Seat,
  SEAT_COUNT,
  type Trump,
} from '../core/cards';
import { type Hands, nextDealer, seatAfter } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type PerSeat, seatValue } from '../core/seats';
import { type CompletedTrick, playableCards, type TrickPlay, trickWinner } from '../core/trick';
import { beats, type Bid, isTrump, TRUMPS } from './bidding';
import { DEFAULT_RULE_CONFIG, type RuleConfig } from './config';

/** GAME_RULES §1 — the total number of tricks in a round (13 cards per hand). */
export const TRICKS_PER_ROUND = HAND_SIZE;

/**
 * The phases of a round (GAME_RULES §3–§5). `DASH_CALLING` (§3.3: each seat is asked once, on its own,
 * whether it Dash Calls) comes before `CALLING` when the room allows Dash Calls. `REDEAL` (§3.6: the
 * next dealer deals again) and `ENDED` (13 tricks played, §5.4) are terminal.
 */
export type RoundPhase = 'DASH_CALLING' | 'CALLING' | 'ESTIMATING' | 'PLAYING' | 'REDEAL' | 'ENDED';

/** A move a seat can make. The API validates the payload shape with Zod too. */
export type RoundAction =
  | { readonly type: 'PASS' }
  | { readonly type: 'CALL'; readonly tricks: number; readonly trump: Trump }
  | { readonly type: 'DASH_CALL' }
  /** GAME_RULES §3.3 — the answer "no" when asked about a Dash Call before the call phase. */
  | { readonly type: 'NO_DASH_CALL' }
  | { readonly type: 'ESTIMATE'; readonly tricks: number }
  | { readonly type: 'PLAY_CARD'; readonly card: Card };

/** What everyone at the table knows about one seat. */
export interface SeatStatus {
  /** GAME_RULES §3.3 — whether the seat has made any move in the call phase (Dash Call timing). */
  readonly hasActed: boolean;
  /** GAME_RULES §3.4 — passing is final for the round. */
  readonly passed: boolean;
  /** GAME_RULES §3.3 — promised 0 tricks; out of the call phase, estimate fixed at 0. */
  readonly dashCall: boolean;
  /** The seat's latest call in the call phase, if any. */
  readonly lastCall: Bid | null;
  /** GAME_RULES §4 — the seat's estimate (the Caller's is their call), once known. */
  readonly estimate: number | null;
}

/** GAME_RULES §3.2 — the highest call so far and who made it. */
export interface HighestCall extends Bid {
  readonly seat: Seat;
}

/** GAME_RULES §4.5 — total estimates above / below 13. `exact` only happens when nobody estimates. */
export type Balance = 'over' | 'under' | 'exact';

/**
 * Everything about a round that every seat may see. Deliberately has no hands: {@link SeatView}
 * is built from this plus the viewer's own hand, so another seat's cards cannot leak through it.
 */
export interface PublicRoundState {
  readonly config: RuleConfig;
  readonly dealer: Seat;
  readonly phase: RoundPhase;
  /** Whose move it is; in `PLAYING` it is the Caller, who leads the first trick (§3.5). */
  readonly turn: Seat | null;
  readonly seats: PerSeat<SeatStatus>;
  readonly highestCall: HighestCall | null;
  /** GAME_RULES §3.5 — the winner of the call phase. */
  readonly caller: Seat | null;
  /** GAME_RULES §3.5 — the Caller's number and the round's trump. */
  readonly contract: Bid | null;
  /** GAME_RULES §4.1 — the seats that estimate, in order (after the Caller, Dash Callers skipped). */
  readonly estimationOrder: readonly Seat[];
  /** GAME_RULES §4.5 — the sum of all estimates once estimation is over. */
  readonly totalEstimate: number | null;
  readonly balance: Balance | null;
  readonly handSizes: PerSeat<number>;
  /** GAME_RULES §5 — the cards on the table in the trick being played, in play order. */
  readonly currentTrick: readonly TrickPlay[];
  /** GAME_RULES §5 — every finished trick, in order. Played cards are public. */
  readonly completedTricks: readonly CompletedTrick[];
  /** GAME_RULES §5.3 — tricks taken so far by each seat. */
  readonly tricksWon: PerSeat<number>;
}

/** The server's full state of a round: public info plus every hand. Never sent to a client. */
export interface RoundState extends PublicRoundState {
  readonly hands: Hands;
}

/** What one seat is allowed to see: its own hand and the public state. No other hands, by type. */
export interface SeatView extends PublicRoundState {
  readonly seat: Seat;
  readonly hand: Hand;
}

/** What changed after a move; every event is public (no cards). */
export type RoundEvent =
  | { readonly type: 'PASSED'; readonly seat: Seat }
  | { readonly type: 'CALLED'; readonly seat: Seat; readonly tricks: number; readonly trump: Trump }
  | { readonly type: 'DASH_CALLED'; readonly seat: Seat }
  | { readonly type: 'NO_DASH_CALL'; readonly seat: Seat }
  | {
      readonly type: 'CALLER_DECIDED';
      readonly seat: Seat;
      readonly tricks: number;
      readonly trump: Trump;
    }
  | { readonly type: 'REDEAL'; readonly nextDealer: Seat }
  | {
      readonly type: 'ESTIMATED';
      readonly seat: Seat;
      readonly tricks: number;
      /** GAME_RULES §4.2 — same number as the Caller. */
      readonly with: boolean;
      /** GAME_RULES §4.3 — estimated 0. */
      readonly dash: boolean;
    }
  | { readonly type: 'ESTIMATION_DONE'; readonly total: number; readonly balance: Balance }
  | { readonly type: 'CARD_PLAYED'; readonly seat: Seat; readonly card: Card }
  | {
      readonly type: 'TRICK_WON';
      readonly seat: Seat;
      /** 1-based number of the trick in the round. */
      readonly trick: number;
      readonly plays: readonly TrickPlay[];
    }
  | { readonly type: 'ROUND_ENDED'; readonly tricksWon: PerSeat<number> }
  | { readonly type: 'PHASE_CHANGED'; readonly phase: RoundPhase }
  | { readonly type: 'TURN'; readonly seat: Seat };

/** A successful move: the next state and what happened, in order. */
export interface ApplyResult {
  readonly state: RoundState;
  readonly events: readonly RoundEvent[];
}

const SEATS: PerSeat<Seat> = [0, 1, 2, 3];

const INITIAL_STATUS: SeatStatus = Object.freeze({
  hasActed: false,
  passed: false,
  dashCall: false,
  lastCall: null,
  estimate: null,
});

function freezeRound(state: RoundState): RoundState {
  return Object.freeze({
    ...state,
    seats: Object.freeze(
      state.seats.map((s) => Object.freeze({ ...s })),
    ) as unknown as PerSeat<SeatStatus>,
    estimationOrder: Object.freeze([...state.estimationOrder]),
    currentTrick: Object.freeze(state.currentTrick.map((play) => Object.freeze({ ...play }))),
    completedTricks: Object.freeze(
      state.completedTricks.map((trick) =>
        Object.freeze({
          plays: Object.freeze(trick.plays.map((play) => Object.freeze({ ...play }))),
          winner: trick.winner,
        }),
      ),
    ),
    tricksWon: Object.freeze([...state.tricksWon]) as unknown as PerSeat<number>,
    handSizes: Object.freeze([...state.handSizes]) as unknown as PerSeat<number>,
    hands: Object.freeze(state.hands.map((hand) => Object.freeze([...hand]))) as unknown as Hands,
  });
}

function updateSeat(
  seats: PerSeat<SeatStatus>,
  seat: Seat,
  patch: Partial<SeatStatus>,
): PerSeat<SeatStatus> {
  return SEATS.map((s) =>
    s === seat ? { ...seatValue(seats, s), ...patch } : seatValue(seats, s),
  ) as unknown as PerSeat<SeatStatus>;
}

const isOut = (status: SeatStatus): boolean => status.passed || status.dashCall;

/** GAME_RULES §3.3 — whether a round opens by asking every seat about a Dash Call. */
const asksDashCalls = (config: RuleConfig): boolean =>
  config.dashCallEnabled && config.maxDashCallsPerRound > 0;

/**
 * Starts a freshly dealt round (GAME_RULES §3.1, §3.3): the player after the dealer acts first, in the
 * Dash Call question when the room allows Dash Calls, else straight in the call phase. `hands` must be the 4 × 13 cards of one full deck. Throws on bad input (a programming error,
 * not a player move).
 */
export function createRound(
  dealer: Seat,
  hands: Hands,
  config: RuleConfig = DEFAULT_RULE_CONFIG,
): RoundState {
  if (!isSeat(dealer)) {
    throw new EngineError('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(dealer)}`);
  }
  if (
    (hands as readonly Hand[]).length !== SEAT_COUNT ||
    hands.some((hand) => hand.length !== HAND_SIZE)
  ) {
    throw new EngineError(
      'INVALID_DECK',
      `A round needs ${SEAT_COUNT} hands of ${HAND_SIZE} cards`,
    );
  }
  assertFullDeck(hands.flat());
  return freezeRound({
    config,
    dealer,
    phase: asksDashCalls(config) ? 'DASH_CALLING' : 'CALLING',
    turn: seatAfter(dealer),
    seats: [INITIAL_STATUS, INITIAL_STATUS, INITIAL_STATUS, INITIAL_STATUS],
    highestCall: null,
    caller: null,
    contract: null,
    estimationOrder: [],
    totalEstimate: null,
    balance: null,
    handSizes: [HAND_SIZE, HAND_SIZE, HAND_SIZE, HAND_SIZE],
    currentTrick: [],
    completedTricks: [],
    tricksWon: [0, 0, 0, 0],
    hands,
  });
}

function fail(code: EngineErrorCode, message: string): EngineError {
  return new EngineError(code, message);
}

/** Rejects payloads no client could legally send (the API's Zod schema should already stop them). */
function checkShape(action: RoundAction, config: RuleConfig): EngineError | null {
  const candidate = action as { type?: unknown; tricks?: unknown; trump?: unknown } | null;
  switch (candidate?.type) {
    case 'PASS':
    case 'DASH_CALL':
    case 'NO_DASH_CALL':
      return null;
    case 'CALL':
      return Number.isInteger(candidate.tricks) &&
        (candidate.tricks as number) <= config.maxCall &&
        isTrump(candidate.trump)
        ? null
        : fail('INVALID_ACTION', `A call needs whole tricks ≤ ${config.maxCall} and a trump`);
    case 'ESTIMATE':
      return Number.isInteger(candidate.tricks)
        ? null
        : fail('INVALID_ACTION', 'An estimate needs whole tricks');
    case 'PLAY_CARD':
      return isCard((candidate as { card?: unknown }).card)
        ? null
        : fail('INVALID_ACTION', 'Play a card id (0–51)');
    default:
      return fail('INVALID_ACTION', `Unknown action: ${String(candidate?.type)}`);
  }
}

/**
 * Config `allPass: 'dealerMustCall'` (§3.6 alternative) — with no call yet and everyone else out, the
 * last seat still in (the dealer, unless the dealer Dash Called) may not pass, so the round always
 * gets a Caller.
 */
function dealerMustCall(state: RoundState, seat: Seat): boolean {
  return (
    state.config.allPass === 'dealerMustCall' &&
    state.highestCall === null &&
    SEATS.every((s) => s === seat || isOut(seatValue(state.seats, s)))
  );
}

function dashCallCount(state: PublicRoundState): number {
  return state.seats.filter((s) => s.dashCall).length;
}

/** GAME_RULES §3.3 — whether a Dash Call is still open in the Dash Call question. */
function dashCallError(state: RoundState): EngineError | null {
  if (!state.config.dashCallEnabled)
    return fail('DASH_CALL_NOT_ALLOWED', 'Dash Call is disabled in this room');
  if (dashCallCount(state) >= state.config.maxDashCallsPerRound) {
    return fail(
      'DASH_CALL_LIMIT',
      `At most ${state.config.maxDashCallsPerRound} Dash Calls per round`,
    );
  }
  return null;
}

/** GAME_RULES §3.1–§3.2 — whether `bid` is a legal call right now. */
function callError(state: RoundState, bid: Bid): EngineError | null {
  if (bid.tricks < state.config.minCall) {
    return fail('CALL_TOO_LOW', `The minimum call is ${state.config.minCall}`);
  }
  if (!beats(bid, state.highestCall)) {
    return fail(
      'CALL_NOT_HIGHER',
      'A call must beat the highest call (more tricks, or same tricks and a higher trump)',
    );
  }
  return null;
}

/**
 * GAME_RULES §3.3 — before the call phase, each seat in turn from the player after the dealer answers
 * on its own whether it Dash Calls. The question ends after the dealer answers, or as soon as the
 * Dash Call limit is reached (nobody left could Dash Call), and the call phase starts.
 */
function applyDashCalling(
  state: RoundState,
  seat: Seat,
  action: RoundAction,
): ApplyResult | EngineError {
  if (action.type !== 'DASH_CALL' && action.type !== 'NO_DASH_CALL') {
    return fail('WRONG_PHASE', 'First say whether you Dash Call');
  }
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  let seats = state.seats;
  let event: RoundEvent;
  if (action.type === 'DASH_CALL') {
    const error = dashCallError(state);
    if (error) return error;
    seats = updateSeat(state.seats, seat, { dashCall: true });
    event = { type: 'DASH_CALLED', seat };
  } else {
    event = { type: 'NO_DASH_CALL', seat };
  }
  const next: RoundState = { ...state, seats };
  const events: RoundEvent[] = [event];
  if (seat === state.dealer || dashCallCount(next) >= state.config.maxDashCallsPerRound) {
    return startCalling(next, events);
  }
  const turn = seatAfter(seat);
  events.push({ type: 'TURN', seat: turn });
  return { state: freezeRound({ ...next, turn }), events };
}

/** GAME_RULES §3.1 — the call phase opens with the first seat after the dealer that is still in. */
function startCalling(state: RoundState, events: RoundEvent[]): ApplyResult {
  let turn = seatAfter(state.dealer);
  // At most 3 Dash Calls are possible (config), so a seat is always left to call or pass.
  while (isOut(seatValue(state.seats, turn))) turn = seatAfter(turn);
  events.push({ type: 'PHASE_CHANGED', phase: 'CALLING' }, { type: 'TURN', seat: turn });
  return { state: freezeRound({ ...state, phase: 'CALLING', turn }), events };
}

function applyCalling(
  state: RoundState,
  seat: Seat,
  action: RoundAction,
): ApplyResult | EngineError {
  if (action.type === 'ESTIMATE')
    return fail('WRONG_PHASE', 'Estimates start after the call phase');
  if (action.type === 'PLAY_CARD') return fail('WRONG_PHASE', 'Play starts after the estimates');
  // §3.3 — a Dash Call is only asked about before the call phase.
  if (action.type === 'DASH_CALL' || action.type === 'NO_DASH_CALL') {
    return fail('WRONG_PHASE', 'Dash Calls are asked before the call phase');
  }
  // §3.4 — passing (and Dash Calling, §3.3) takes a seat out of the call phase for good.
  if (isOut(seatValue(state.seats, seat)))
    return fail('ALREADY_PASSED', 'You are out of the call phase for this round');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  const mustCall = dealerMustCall(state, seat);

  let seats: PerSeat<SeatStatus>;
  let highestCall = state.highestCall;
  let event: RoundEvent;
  if (action.type === 'PASS') {
    if (mustCall) return fail('MUST_CALL', 'Everyone else passed: the dealer must call');
    seats = updateSeat(state.seats, seat, { hasActed: true, passed: true });
    event = { type: 'PASSED', seat };
  } else {
    const bid: Bid = { tricks: action.tricks, trump: action.trump };
    const error = callError(state, bid);
    if (error) return error;
    seats = updateSeat(state.seats, seat, { hasActed: true, lastCall: bid });
    highestCall = { seat, ...bid };
    event = { type: 'CALLED', seat, ...bid };
  }
  return advanceCalling({ ...state, seats, highestCall }, seat, [event]);
}

/** GAME_RULES §3.4–§3.6 — ends the call phase or hands the turn to the next seat still in it. */
function advanceCalling(state: RoundState, lastSeat: Seat, events: RoundEvent[]): ApplyResult {
  const active = SEATS.filter((s) => !isOut(seatValue(state.seats, s)));
  const highest = state.highestCall;
  // §3.4 — everyone else is out after the last call: the highest caller wins the call phase.
  if (highest !== null && active.length === 1) return startEstimation(state, highest, events);
  // §3.6 — nobody called: the next dealer deals again, the round number does not advance.
  if (highest === null && active.length === 0) {
    events.push(
      { type: 'REDEAL', nextDealer: nextDealer(state.dealer) },
      { type: 'PHASE_CHANGED', phase: 'REDEAL' },
    );
    return { state: freezeRound({ ...state, phase: 'REDEAL', turn: null }), events };
  }
  // §3.1 — turns go clockwise, skipping seats that are out. `active` is never empty here.
  let turn = seatAfter(lastSeat);
  while (isOut(seatValue(state.seats, turn))) turn = seatAfter(turn);
  events.push({ type: 'TURN', seat: turn });
  return { state: freezeRound({ ...state, turn }), events };
}

/** GAME_RULES §3.5 / §4.1 — fixes the Caller, the trump and the estimation order. */
function startEstimation(
  state: RoundState,
  highest: HighestCall,
  events: RoundEvent[],
): ApplyResult {
  const caller = highest.seat;
  const contract: Bid = { tricks: highest.tricks, trump: highest.trump };
  events.push({ type: 'CALLER_DECIDED', seat: caller, ...contract });
  // §4.1 — the Caller's estimate is their call; a Dash Caller's is fixed at 0 (§3.3).
  const seats = SEATS.map((s) => ({
    ...seatValue(state.seats, s),
    estimate: s === caller ? contract.tricks : seatValue(state.seats, s).dashCall ? 0 : null,
  })) as unknown as PerSeat<SeatStatus>;
  // §4.1 — starting after the Caller, every other player except Dash Callers, clockwise.
  const estimationOrder = [1, 2, 3]
    .map((step) => seatAfter(caller, step))
    .filter((s) => !seatValue(seats, s).dashCall);
  const next: RoundState = { ...state, seats, caller, contract, estimationOrder };
  const first = estimationOrder[0];
  if (first === undefined) return finishEstimation(next, events);
  events.push({ type: 'PHASE_CHANGED', phase: 'ESTIMATING' }, { type: 'TURN', seat: first });
  return { state: freezeRound({ ...next, phase: 'ESTIMATING', turn: first }), events };
}

function pendingEstimators(state: PublicRoundState): Seat[] {
  return state.estimationOrder.filter((s) => seatValue(state.seats, s).estimate === null);
}

function estimateSum(state: PublicRoundState): number {
  return state.seats.reduce((sum, s) => sum + (s.estimate ?? 0), 0);
}

/**
 * GAME_RULES §4.4 — the risk rule: the last player to estimate may not bring the total to 13.
 * Returns the forbidden number for the seat about to estimate, or null when none is forbidden
 * (also when the room turned the rule off).
 */
function forbiddenEstimate(state: PublicRoundState): number | null {
  if (!state.config.riskRule || pendingEstimators(state).length !== 1) return null;
  return TRICKS_PER_ROUND - estimateSum(state);
}

function applyEstimating(
  state: RoundState,
  seat: Seat,
  action: RoundAction,
): ApplyResult | EngineError {
  if (action.type !== 'ESTIMATE')
    return fail('WRONG_PHASE', 'The call phase is over: estimate your tricks');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn to estimate');
  // Reaching ESTIMATING guarantees a contract; the fallback keeps the type checker honest.
  const max = state.contract?.tricks ?? 0;
  // §4.1 — from 0 up to the Caller's number.
  if (action.tricks < 0 || action.tricks > max) {
    return fail('ESTIMATE_OUT_OF_RANGE', `Estimate between 0 and the call (${max})`);
  }
  if (action.tricks === forbiddenEstimate(state)) {
    return fail('RISK_TOTAL_13', `The last estimate may not make the total ${TRICKS_PER_ROUND}`);
  }
  const seats = updateSeat(state.seats, seat, { estimate: action.tricks });
  const events: RoundEvent[] = [
    // §4.2 With = same number as the Caller; §4.3 Dash = 0.
    {
      type: 'ESTIMATED',
      seat,
      tricks: action.tricks,
      with: action.tricks === max,
      dash: action.tricks === 0,
    },
  ];
  const next: RoundState = { ...state, seats };
  const [following] = pendingEstimators(next);
  if (following === undefined) return finishEstimation(next, events);
  events.push({ type: 'TURN', seat: following });
  return { state: freezeRound({ ...next, turn: following }), events };
}

/** GAME_RULES §4.5 / §3.5 — Over/Under, then play starts with the Caller leading. */
function finishEstimation(state: RoundState, events: RoundEvent[]): ApplyResult {
  const total = estimateSum(state);
  const balance: Balance =
    total > TRICKS_PER_ROUND ? 'over' : total < TRICKS_PER_ROUND ? 'under' : 'exact';
  const turn = state.caller;
  events.push(
    { type: 'ESTIMATION_DONE', total, balance },
    { type: 'PHASE_CHANGED', phase: 'PLAYING' },
  );
  if (turn !== null) events.push({ type: 'TURN', seat: turn });
  return {
    state: freezeRound({ ...state, phase: 'PLAYING', turn, totalEstimate: total, balance }),
    events,
  };
}

/** GAME_RULES §5.2 — whether `seat` may play `card` now (ignoring whose turn it is). */
function playError(state: RoundState, seat: Seat, card: Card): EngineError | null {
  const hand = seatValue(state.hands, seat);
  if (!hand.includes(card)) return fail('CARD_NOT_IN_HAND', 'That card is not in your hand');
  if (!playableCards(hand, state.currentTrick).includes(card)) {
    return fail('MUST_FOLLOW_SUIT', 'You must follow the led suit');
  }
  return null;
}

function applyPlaying(
  state: RoundState,
  seat: Seat,
  action: RoundAction,
): ApplyResult | EngineError {
  if (action.type !== 'PLAY_CARD') return fail('WRONG_PHASE', 'Estimates are over: play a card');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn to play');
  const error = playError(state, seat, action.card);
  if (error) return error;
  const { card } = action;
  const hands = SEATS.map((s) =>
    s === seat ? seatValue(state.hands, s).filter((c) => c !== card) : seatValue(state.hands, s),
  ) as unknown as Hands;
  const handSizes = hands.map((hand) => hand.length) as unknown as PerSeat<number>;
  const currentTrick = [...state.currentTrick, { seat, card }];
  const events: RoundEvent[] = [{ type: 'CARD_PLAYED', seat, card }];
  const next: RoundState = { ...state, hands, handSizes, currentTrick };
  // §5.1 — clockwise until all four seats have played to the trick.
  if (currentTrick.length < SEAT_COUNT) {
    const turn = seatAfter(seat);
    events.push({ type: 'TURN', seat: turn });
    return { state: freezeRound({ ...next, turn }), events };
  }
  return finishTrick(next, currentTrick, events);
}

/** GAME_RULES §5.1, §5.3–§5.4 — settles a full trick; the winner leads next, or the round ends. */
function finishTrick(
  state: RoundState,
  plays: readonly TrickPlay[],
  events: RoundEvent[],
): ApplyResult {
  // Reaching PLAYING guarantees a contract; Sans is a harmless fallback for the type checker.
  const winner = trickWinner(plays, state.contract?.trump ?? 'sans');
  const completedTricks = [...state.completedTricks, { plays, winner }];
  const tricksWon = SEATS.map(
    (s) => seatValue(state.tricksWon, s) + (s === winner ? 1 : 0),
  ) as unknown as PerSeat<number>;
  events.push({ type: 'TRICK_WON', seat: winner, trick: completedTricks.length, plays });
  const next: RoundState = { ...state, currentTrick: [], completedTricks, tricksWon };
  // §5.4 — 13 tricks per round.
  if (completedTricks.length === TRICKS_PER_ROUND) {
    events.push({ type: 'ROUND_ENDED', tricksWon }, { type: 'PHASE_CHANGED', phase: 'ENDED' });
    return { state: freezeRound({ ...next, phase: 'ENDED', turn: null }), events };
  }
  events.push({ type: 'TURN', seat: winner });
  return { state: freezeRound({ ...next, turn: winner }), events };
}

/**
 * Applies one seat's move to the round (GAME_RULES §3–§5). Pure: returns the next state and the
 * public events, or an {@link EngineError} explaining why the move is illegal (the state is untouched).
 * The seat must come from the authenticated connection, never from the payload.
 */
export function apply(
  state: RoundState,
  seat: Seat,
  action: RoundAction,
): ApplyResult | EngineError {
  if (!isSeat(seat))
    return fail('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);
  const shapeError = checkShape(action, state.config);
  if (shapeError) return shapeError;
  switch (state.phase) {
    case 'DASH_CALLING':
      return applyDashCalling(state, seat, action);
    case 'CALLING':
      return applyCalling(state, seat, action);
    case 'ESTIMATING':
      return applyEstimating(state, seat, action);
    case 'PLAYING':
      return applyPlaying(state, seat, action);
    default:
      return fail('WRONG_PHASE', `The round is over (${state.phase})`);
  }
}

/**
 * Every move `seat` may make right now — the single source the UI (enabled buttons) and the bots
 * use. Always agrees with {@link apply}: an action is listed exactly when `apply` accepts it.
 * Calls are listed by tricks, then trump low → high.
 */
export function legalActions(state: RoundState, seat: Seat): RoundAction[] {
  if (!isSeat(seat) || state.turn !== seat) return [];
  if (state.phase === 'DASH_CALLING') {
    const actions: RoundAction[] = [];
    if (dashCallError(state) === null) actions.push({ type: 'DASH_CALL' });
    actions.push({ type: 'NO_DASH_CALL' });
    return actions;
  }
  if (state.phase === 'CALLING') {
    const actions: RoundAction[] = [];
    const mustCall = dealerMustCall(state, seat);
    if (!mustCall) actions.push({ type: 'PASS' });
    for (let tricks = state.config.minCall; tricks <= state.config.maxCall; tricks++) {
      for (const trump of TRUMPS) {
        if (beats({ tricks, trump }, state.highestCall))
          actions.push({ type: 'CALL', tricks, trump });
      }
    }
    return actions;
  }
  if (state.phase === 'ESTIMATING') {
    const forbidden = forbiddenEstimate(state);
    const max = state.contract?.tricks ?? 0;
    const actions: RoundAction[] = [];
    for (let tricks = 0; tricks <= max; tricks++) {
      if (tricks !== forbidden) actions.push({ type: 'ESTIMATE', tricks });
    }
    return actions;
  }
  if (state.phase === 'PLAYING') {
    return playableCards(seatValue(state.hands, seat), state.currentTrick).map((card) => ({
      type: 'PLAY_CARD',
      card,
    }));
  }
  return [];
}

/**
 * The round as `seat` may see it: its own hand plus public information (Engineering Standards §10).
 * Built field by field from an allow-list, so a field added to {@link RoundState} later is not
 * leaked by accident; {@link SeatView} has no `hands` field at the type level.
 */
export function viewFor(state: RoundState, seat: Seat): SeatView {
  if (!isSeat(seat))
    throw new EngineError('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);
  return {
    seat,
    hand: seatValue(state.hands, seat),
    config: state.config,
    dealer: state.dealer,
    phase: state.phase,
    turn: state.turn,
    seats: state.seats,
    highestCall: state.highestCall,
    caller: state.caller,
    contract: state.contract,
    estimationOrder: state.estimationOrder,
    totalEstimate: state.totalEstimate,
    balance: state.balance,
    handSizes: state.handSizes,
    currentTrick: state.currentTrick,
    completedTricks: state.completedTricks,
    tricksWon: state.tricksWon,
  };
}
