import {
  assertFullDeck,
  type Card,
  type Hand,
  HAND_SIZE,
  isCard,
  isSeat,
  rankOf,
  type Seat,
  SEAT_COUNT,
  suitOf,
  SUITS,
} from '../core/cards';
import { type Hands, seatAfter } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type PerSeat, seatValue } from '../core/seats';
import { deepFreeze } from '../core/snapshot';
import { type CompletedTrick, playableCards, type TrickPlay, trickWinner } from '../core/trick';
import {
  canDouble,
  doublableCards,
  isDiamond,
  isQueen,
  isTrickContract,
  isTrixContract,
  KING_OF_HEARTS,
  kingdomContracts,
  type TrixContract,
} from './contracts';

import type { TrixRuleConfig } from './config';

/**
 * The phases of a round (TRIX_RULES §3–§8): the king chooses the game, players may double (§6),
 * then tricks are played (§5, §7) or cards go into the layout (§8). `ENDED` is terminal.
 */
export type TrixPhase = 'CHOOSING' | 'DOUBLING' | 'PLAYING' | 'LAYOUT' | 'ENDED';

/** A move a seat can make. */
export type TrixAction =
  | { readonly type: 'CHOOSE_CONTRACT'; readonly contract: TrixContract }
  /** §6 — the cards a seat doubles; none is an answer too. */
  | { readonly type: 'DOUBLE'; readonly cards: readonly Card[] }
  | { readonly type: 'PLAY_CARD'; readonly card: Card }
  /** §8.2 — only in Trix, and only with no card that fits. */
  | { readonly type: 'PASS' };

/** §6 — a doubled card and who doubled it. */
export interface TrixDouble {
  readonly seat: Seat;
  readonly card: Card;
}

/** §8.1 — one suit's row in the layout: the lowest and highest rank on the table. */
export interface TrixRow {
  readonly low: number;
  readonly high: number;
}

/** The four rows of the layout, in {@link SUITS} order; null until the suit's Jack is played. */
export type TrixRows = readonly [TrixRow | null, TrixRow | null, TrixRow | null, TrixRow | null];

/**
 * Everything about a round that every seat may see. Deliberately has no hands: a seat's view is
 * built from this plus the viewer's own hand.
 */
export interface PublicTrixRound {
  readonly config: TrixRuleConfig;
  readonly dealer: Seat;
  /** §3 — whose kingdom it is. */
  readonly king: Seat;
  /** §3.3 — the games of this kingdom played before this round. */
  readonly played: readonly TrixContract[];
  readonly phase: TrixPhase;
  readonly turn: Seat | null;
  /** The game of this round, once the king has chosen. */
  readonly contract: TrixContract | null;
  /** §6 — every doubled card, public as soon as it is doubled. */
  readonly doubles: readonly TrixDouble[];
  /** §6.1 — the seats that have answered, in order. Every seat answers, so a turn reveals no card. */
  readonly answered: readonly Seat[];
  readonly handSizes: PerSeat<number>;
  /** §5 — the trick being played. */
  readonly currentTrick: readonly TrickPlay[];
  /** §5 — every finished trick, in order. Played cards are public. */
  readonly completedTricks: readonly CompletedTrick[];
  /** §4 — tricks taken so far by each seat. */
  readonly tricksWon: PerSeat<number>;
  /** §8 — the layout. */
  readonly rows: TrixRows;
  /** §8 — every card played to the layout, in order. */
  readonly layoutPlays: readonly TrickPlay[];
  /** §8.3 — the players who are out, first out first. */
  readonly finished: readonly Seat[];
}

/** The server's full state of a round: public info plus every hand. Never sent to a client. */
export interface TrixRoundState extends PublicTrixRound {
  readonly hands: Hands;
}

/** What one seat may see: its own hand and the public state. No other hands, by type. */
export interface TrixSeatView extends PublicTrixRound {
  readonly seat: Seat;
  readonly hand: Hand;
}

/** What changed after a move; every event is public (no hidden cards). */
export type TrixRoundEvent =
  | { readonly type: 'CONTRACT_CHOSEN'; readonly seat: Seat; readonly contract: TrixContract }
  | { readonly type: 'DOUBLED'; readonly seat: Seat; readonly cards: readonly Card[] }
  | { readonly type: 'CARD_PLAYED'; readonly seat: Seat; readonly card: Card }
  | {
      readonly type: 'TRICK_WON';
      readonly seat: Seat;
      /** 1-based number of the trick in the round. */
      readonly trick: number;
      readonly plays: readonly TrickPlay[];
    }
  | { readonly type: 'PASSED'; readonly seat: Seat }
  | { readonly type: 'PLAYER_OUT'; readonly seat: Seat; readonly place: number }
  | { readonly type: 'ROUND_ENDED' }
  | { readonly type: 'PHASE_CHANGED'; readonly phase: TrixPhase }
  | { readonly type: 'TURN'; readonly seat: Seat };

export interface TrixRoundStep {
  readonly state: TrixRoundState;
  readonly events: readonly TrixRoundEvent[];
}

const SEATS: PerSeat<Seat> = [0, 1, 2, 3];
const JACK = 11;

function fail(code: EngineErrorCode, message: string): EngineError {
  return new EngineError(code, message);
}

const badSeat = (seat: unknown): EngineError =>
  fail('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);

/** `values` with the value of `seat` replaced. */
function withSeat<T>(values: PerSeat<T>, seat: Seat, value: T): PerSeat<T> {
  return SEATS.map((s) => (s === seat ? value : seatValue(values, s))) as unknown as PerSeat<T>;
}

/** The seats in play order from `first`. */
function fromSeat(first: Seat): Seat[] {
  return [0, 1, 2, 3].map((step) => seatAfter(first, step));
}

/**
 * Opens a freshly dealt round: the king chooses one of the games of their kingdom not played yet
 * (§3.3). Throws on bad input (a programming error, not a player's move).
 */
export function createTrixRound(
  dealer: Seat,
  king: Seat,
  played: readonly TrixContract[],
  hands: Hands,
  config: TrixRuleConfig,
): TrixRoundState {
  if (!isSeat(dealer)) throw badSeat(dealer);
  if (!isSeat(king)) throw badSeat(king);
  if (hands.some((hand) => hand.length !== HAND_SIZE)) {
    throw fail('INVALID_DECK', `Every hand needs ${HAND_SIZE} cards`);
  }
  assertFullDeck(hands.flat());
  const games = kingdomContracts(config);
  if (played.some((game) => !games.includes(game)) || played.length >= games.length) {
    throw fail('INVALID_ACTION', 'The kingdom has no game left to choose');
  }
  return deepFreeze({
    config,
    dealer,
    king,
    played: [...played],
    phase: 'CHOOSING',
    turn: king,
    contract: null,
    doubles: [],
    answered: [],
    handSizes: [HAND_SIZE, HAND_SIZE, HAND_SIZE, HAND_SIZE],
    currentTrick: [],
    completedTricks: [],
    tricksWon: [0, 0, 0, 0],
    rows: [null, null, null, null],
    layoutPlays: [],
    finished: [],
    hands,
  });
}

/** §3.3 — the games the king may still choose. */
export function contractsLeft(round: PublicTrixRound): TrixContract[] {
  return kingdomContracts(round.config).filter((game) => !round.played.includes(game));
}

/** Rejects payloads no client could legally send, whatever the state of the round. */
function shapeError(action: TrixAction): EngineError | null {
  const candidate = action as {
    type?: unknown;
    contract?: unknown;
    cards?: unknown;
    card?: unknown;
  } | null;
  switch (candidate?.type) {
    case 'PASS':
      return null;
    case 'CHOOSE_CONTRACT':
      return isTrixContract(candidate.contract)
        ? null
        : fail('INVALID_ACTION', 'Choose one of the games');
    case 'DOUBLE':
      return Array.isArray(candidate.cards) &&
        candidate.cards.length <= 5 &&
        candidate.cards.every(isCard) &&
        new Set(candidate.cards).size === candidate.cards.length
        ? null
        : fail('INVALID_ACTION', 'Double a list of distinct card ids');
    case 'PLAY_CARD':
      return isCard(candidate.card) ? null : fail('INVALID_ACTION', 'Play a card id (0–51)');
    default:
      return fail('INVALID_ACTION', `Unknown action: ${String(candidate?.type)}`);
  }
}

/** §6.1 — whether the game is doubled at all in this room. */
function doubles(round: TrixRoundState, contract: TrixContract): boolean {
  return round.config.doubling && canDouble(contract);
}

function applyChoosing(
  state: TrixRoundState,
  seat: Seat,
  action: TrixAction,
): TrixRoundStep | EngineError {
  if (action.type !== 'CHOOSE_CONTRACT') return fail('WRONG_PHASE', 'The king chooses the game');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  const { contract } = action;
  if (!contractsLeft(state).includes(contract)) {
    return fail('INVALID_ACTION', 'That game is not left in this kingdom');
  }
  const events: TrixRoundEvent[] = [{ type: 'CONTRACT_CHOSEN', seat, contract }];
  const chosen: TrixRoundState = { ...state, contract };
  // §6.1 — doubling starts with the king; every seat answers, holding a card to double or not.
  if (doubles(state, contract)) {
    events.push({ type: 'PHASE_CHANGED', phase: 'DOUBLING' }, { type: 'TURN', seat: state.king });
    return { state: deepFreeze({ ...chosen, phase: 'DOUBLING', turn: state.king }), events };
  }
  return startPlay(chosen, contract, events);
}

/** §5.1, §8.1 — the king leads the first trick, or plays first to the layout. */
function startPlay(
  state: TrixRoundState,
  contract: TrixContract,
  events: TrixRoundEvent[],
): TrixRoundStep {
  const phase: TrixPhase = isTrickContract(contract) ? 'PLAYING' : 'LAYOUT';
  events.push({ type: 'PHASE_CHANGED', phase }, { type: 'TURN', seat: state.king });
  return { state: deepFreeze({ ...state, phase, turn: state.king }), events };
}

function applyDoubling(
  state: TrixRoundState,
  contract: TrixContract,
  seat: Seat,
  action: TrixAction,
): TrixRoundStep | EngineError {
  if (action.type !== 'DOUBLE') return fail('WRONG_PHASE', 'Double, or answer with no card');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  const allowed = doublableCards(seatValue(state.hands, seat), contract);
  if (action.cards.some((card) => !allowed.includes(card))) {
    return fail('INVALID_ACTION', 'You can only double a card of this game that you hold');
  }
  const cards = [...action.cards].sort((a, b) => a - b);
  const next: TrixRoundState = {
    ...state,
    doubles: [...state.doubles, ...cards.map((card) => ({ seat, card }))],
    answered: [...state.answered, seat],
  };
  const events: TrixRoundEvent[] = [{ type: 'DOUBLED', seat, cards }];
  if (next.answered.length === SEAT_COUNT) return startPlay(next, contract, events);
  const turn = seatAfter(seat);
  events.push({ type: 'TURN', seat: turn });
  return { state: deepFreeze({ ...next, turn }), events };
}

/**
 * §5.2–§5.3, §7.2 — the cards `hand` may play on `trick`: follow suit when possible; in the King of
 * Hearts (and Complex) hearts are not led while another suit is in hand, and a player who can't
 * follow suit and holds the K♥ must play it.
 */
export function legalTrickCards(
  hand: Hand,
  trick: readonly TrickPlay[],
  contract: TrixContract,
): Card[] {
  const cards = playableCards(hand, trick);
  if (contract !== 'KING' && contract !== 'COMPLEX') return cards;
  const [lead] = trick;
  if (lead === undefined) {
    const others = cards.filter((card) => suitOf(card) !== 'hearts');
    return others.length > 0 ? others : cards;
  }
  const canFollow = hand.some((card) => suitOf(card) === suitOf(lead.card));
  return !canFollow && hand.includes(KING_OF_HEARTS) ? [KING_OF_HEARTS] : cards;
}

/** §5.4 — true once a trick game has nothing left to score. */
function trickGameOver(contract: TrixContract, tricks: readonly CompletedTrick[]): boolean {
  const taken = tricks.flatMap((trick) => trick.plays.map((play) => play.card));
  switch (contract) {
    case 'KING':
      return taken.includes(KING_OF_HEARTS);
    case 'QUEENS':
      return taken.filter(isQueen).length === 4;
    case 'DIAMONDS':
      return taken.filter(isDiamond).length === HAND_SIZE;
    default:
      return tricks.length === HAND_SIZE;
  }
}

function applyPlaying(
  state: TrixRoundState,
  contract: TrixContract,
  seat: Seat,
  action: TrixAction,
): TrixRoundStep | EngineError {
  if (action.type !== 'PLAY_CARD') return fail('WRONG_PHASE', 'Play a card');
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn to play');
  const { card } = action;
  const hand = seatValue(state.hands, seat);
  if (!hand.includes(card)) return fail('CARD_NOT_IN_HAND', 'That card is not in your hand');
  if (!legalTrickCards(hand, state.currentTrick, contract).includes(card)) {
    return fail('MUST_FOLLOW_SUIT', 'That card may not be played now');
  }
  const left = hand.filter((c) => c !== card);
  const next: TrixRoundState = {
    ...state,
    hands: withSeat(state.hands, seat, left),
    handSizes: withSeat(state.handSizes, seat, left.length),
    currentTrick: [...state.currentTrick, { seat, card }],
  };
  const events: TrixRoundEvent[] = [{ type: 'CARD_PLAYED', seat, card }];
  if (next.currentTrick.length < SEAT_COUNT) {
    const turn = seatAfter(seat);
    events.push({ type: 'TURN', seat: turn });
    return { state: deepFreeze({ ...next, turn }), events };
  }
  // §5.2 — there is never a trump: the highest card of the led suit wins.
  const plays = next.currentTrick;
  const winner = trickWinner(plays, 'sans');
  const completedTricks = [...next.completedTricks, { plays, winner }];
  const tricksWon = withSeat(next.tricksWon, winner, seatValue(next.tricksWon, winner) + 1);
  events.push({ type: 'TRICK_WON', seat: winner, trick: completedTricks.length, plays });
  const settled: TrixRoundState = { ...next, currentTrick: [], completedTricks, tricksWon };
  if (trickGameOver(contract, completedTricks)) return endRound(settled, events);
  events.push({ type: 'TURN', seat: winner });
  return { state: deepFreeze({ ...settled, turn: winner }), events };
}

function endRound(state: TrixRoundState, events: TrixRoundEvent[]): TrixRoundStep {
  events.push({ type: 'ROUND_ENDED' }, { type: 'PHASE_CHANGED', phase: 'ENDED' });
  return { state: deepFreeze({ ...state, phase: 'ENDED', turn: null }), events };
}

/** The row of `card`'s suit. */
function rowOf(rows: TrixRows, card: Card): TrixRow | null {
  return rows.at(SUITS.indexOf(suitOf(card))) ?? null;
}

/** §8.1–§8.2 — true when `card` fits the layout: a Jack of an empty row, or next to a row's end. */
export function fitsLayout(rows: TrixRows, card: Card): boolean {
  const row = rowOf(rows, card);
  const rank = rankOf(card);
  return row === null ? rank === JACK : rank === row.low - 1 || rank === row.high + 1;
}

/** §8.2 — the cards of `hand` that fit the layout. */
export function layoutCards(hand: Hand, rows: TrixRows): Card[] {
  return hand.filter((card) => fitsLayout(rows, card));
}

/** `rows` with `card` added to its suit's row. */
function withCard(rows: TrixRows, card: Card): TrixRows {
  const suit = SUITS.indexOf(suitOf(card));
  const rank = rankOf(card);
  return rows.map((row, index) => {
    if (index !== suit) return row;
    return row === null
      ? { low: rank, high: rank }
      : { low: Math.min(row.low, rank), high: Math.max(row.high, rank) };
  }) as unknown as TrixRows;
}

/** §8.2 — the next player still holding cards. */
function nextInLayout(state: TrixRoundState, seat: Seat): Seat {
  let turn = seatAfter(seat);
  while (state.finished.includes(turn)) turn = seatAfter(turn);
  return turn;
}

function applyLayout(
  state: TrixRoundState,
  seat: Seat,
  action: TrixAction,
): TrixRoundStep | EngineError {
  if (action.type !== 'PLAY_CARD' && action.type !== 'PASS') {
    return fail('WRONG_PHASE', 'Play a card to the layout, or pass');
  }
  if (state.turn !== seat) return fail('NOT_YOUR_TURN', 'It is not your turn');
  const hand = seatValue(state.hands, seat);
  const fitting = layoutCards(hand, state.rows);
  if (action.type === 'PASS') {
    if (fitting.length > 0) return fail('INVALID_ACTION', 'You have a card that fits: play it');
    const turn = nextInLayout(state, seat);
    return {
      state: deepFreeze({ ...state, turn }),
      events: [
        { type: 'PASSED', seat },
        { type: 'TURN', seat: turn },
      ],
    };
  }
  const { card } = action;
  if (!hand.includes(card)) return fail('CARD_NOT_IN_HAND', 'That card is not in your hand');
  if (!fitting.includes(card)) return fail('INVALID_ACTION', 'That card does not fit the layout');
  const left = hand.filter((c) => c !== card);
  let next: TrixRoundState = {
    ...state,
    hands: withSeat(state.hands, seat, left),
    handSizes: withSeat(state.handSizes, seat, left.length),
    rows: withCard(state.rows, card),
    layoutPlays: [...state.layoutPlays, { seat, card }],
  };
  const events: TrixRoundEvent[] = [{ type: 'CARD_PLAYED', seat, card }];
  if (left.length === 0) {
    next = { ...next, finished: [...next.finished, seat] };
    events.push({ type: 'PLAYER_OUT', seat, place: next.finished.length });
  }
  // §8.3 — with three out, the last player takes the last place at once.
  if (next.finished.length === SEAT_COUNT - 1) {
    const last = SEATS.find((s) => !next.finished.includes(s));
    if (last !== undefined) {
      next = { ...next, finished: [...next.finished, last] };
      events.push({ type: 'PLAYER_OUT', seat: last, place: SEAT_COUNT });
    }
    return endRound(next, events);
  }
  const turn = nextInLayout(next, seat);
  events.push({ type: 'TURN', seat: turn });
  return { state: deepFreeze({ ...next, turn }), events };
}

/**
 * Applies one seat's move to the round (TRIX_RULES §3–§8). Pure: returns the next state and the
 * public events, or an {@link EngineError} saying why the move is illegal (the state is untouched).
 * The seat must come from the authenticated connection, never from the payload.
 */
export function applyTrixRound(
  state: TrixRoundState,
  seat: Seat,
  action: TrixAction,
): TrixRoundStep | EngineError {
  if (!isSeat(seat)) return badSeat(seat);
  const error = shapeError(action);
  if (error) return error;
  const { contract } = state;
  switch (state.phase) {
    case 'CHOOSING':
      return applyChoosing(state, seat, action);
    case 'DOUBLING':
      return contract === null
        ? fail('WRONG_PHASE', 'No game chosen')
        : applyDoubling(state, contract, seat, action);
    case 'PLAYING':
      return contract === null
        ? fail('WRONG_PHASE', 'No game chosen')
        : applyPlaying(state, contract, seat, action);
    case 'LAYOUT':
      return applyLayout(state, seat, action);
    default:
      return fail('WRONG_PHASE', `The round is over (${state.phase})`);
  }
}

/** Every move `seat` may make right now. Always agrees with {@link applyTrixRound}. */
export function legalTrixRoundActions(state: TrixRoundState, seat: Seat): TrixAction[] {
  if (!isSeat(seat) || state.turn !== seat) return [];
  const hand = seatValue(state.hands, seat);
  const { contract } = state;
  switch (state.phase) {
    case 'CHOOSING':
      return contractsLeft(state).map((game) => ({ type: 'CHOOSE_CONTRACT', contract: game }));
    case 'DOUBLING': {
      if (contract === null) return [];
      // Every subset of the seat's doublable cards (at most the K♥ and four queens).
      const cards = doublableCards(hand, contract);
      const subsets: Card[][] = [[]];
      for (const card of cards) {
        for (const subset of [...subsets]) subsets.push([...subset, card]);
      }
      return subsets.map((subset) => ({ type: 'DOUBLE', cards: subset }));
    }
    case 'PLAYING':
      return contract === null
        ? []
        : legalTrickCards(hand, state.currentTrick, contract).map((card) => ({
            type: 'PLAY_CARD',
            card,
          }));
    case 'LAYOUT': {
      const fitting = layoutCards(hand, state.rows);
      return fitting.length === 0
        ? [{ type: 'PASS' }]
        : fitting.map((card) => ({ type: 'PLAY_CARD', card }));
    }
    default:
      return [];
  }
}

/**
 * The round as `seat` may see it: its own hand plus public information (Engineering Standards §10),
 * built field by field from an allow-list.
 */
export function trixRoundViewFor(state: TrixRoundState, seat: Seat): TrixSeatView {
  if (!isSeat(seat)) throw badSeat(seat);
  return {
    seat,
    hand: seatValue(state.hands, seat),
    config: state.config,
    dealer: state.dealer,
    king: state.king,
    played: state.played,
    phase: state.phase,
    turn: state.turn,
    contract: state.contract,
    doubles: state.doubles,
    answered: state.answered,
    handSizes: state.handSizes,
    currentTrick: state.currentTrick,
    completedTricks: state.completedTricks,
    tricksWon: state.tricksWon,
    rows: state.rows,
    layoutPlays: state.layoutPlays,
    finished: state.finished,
  };
}

/** The seats in play order from the king: the order of doubling (§6.1). */
export function seatsFromKing(round: PublicTrixRound): Seat[] {
  return fromSeat(round.king);
}
