import { EngineError } from './errors';

/** GAME_RULES §1 — four seats around the table, always (bots fill empty seats). */
export const SEAT_COUNT = 4;

/** GAME_RULES §1 — one standard 52-card deck. */
export const DECK_SIZE = 52;

/** GAME_RULES §2.3 — each seat is dealt exactly 13 cards, so there are 13 tricks per round. */
export const HAND_SIZE = DECK_SIZE / SEAT_COUNT;

/** Cards per suit (2 … A). */
const RANKS_PER_SUIT = 13;

/**
 * GAME_RULES §1 — the four suits, ordered **low → high** by the call-breaking order
 * (♣ < ♦ < ♥ < ♠; Sans sits above all of them, see {@link Trump}). The index of a suit in this
 * array is part of the card id and therefore of the commit-reveal byte format (§2): never reorder it.
 */
export const SUITS = ['clubs', 'diamonds', 'hearts', 'spades'] as const;

export type Suit = (typeof SUITS)[number];

/** GAME_RULES §3 — the trump of a round: a suit, or Sans (no trump). */
export type Trump = Suit | 'sans';

/** GAME_RULES §1 — ranks as numbers, 2 … 10, J = 11, Q = 12, K = 13, A = 14 (A is high). */
export type Rank = 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14;

/** Lowest and highest rank value. */
export const MIN_RANK = 2;
export const MAX_RANK = 14;

/**
 * A card as a compact id 0–51: `suitIndex × 13 + (rank − 2)`, with the suit index from
 * {@link SUITS}. Ids are what the server stores, hashes (§2) and sends; the helpers below are the
 * only place that knows the encoding.
 */
export type Card = number;

/** GAME_RULES §1 — a seat number 0–3, clockwise. */
export type Seat = 0 | 1 | 2 | 3;

/** GAME_RULES §2.3 — the cards one seat holds. */
export type Hand = readonly Card[];

/** The 52 ids in canonical (unshuffled) order: ♣2 … ♣A, ♦2 … ♦A, ♥2 … ♥A, ♠2 … ♠A. */
export function createDeck(): Card[] {
  return Array.from({ length: DECK_SIZE }, (_, id) => id);
}

/** True when `value` is a valid card id (an integer 0–51). */
export function isCard(value: unknown): value is Card {
  return Number.isInteger(value) && (value as number) >= 0 && (value as number) < DECK_SIZE;
}

/** True when `value` is a valid seat number (an integer 0–3). */
export function isSeat(value: unknown): value is Seat {
  return Number.isInteger(value) && (value as number) >= 0 && (value as number) < SEAT_COUNT;
}

function invalidCard(card: Card): never {
  throw new EngineError('INVALID_CARD', `Not a card id (0–${DECK_SIZE - 1}): ${String(card)}`);
}

function assertCard(card: Card): void {
  if (!isCard(card)) invalidCard(card);
}

/** GAME_RULES §1 — the id of the card with this suit and rank. */
export function cardOf(suit: Suit, rank: Rank): Card {
  const suitIndex = SUITS.indexOf(suit);
  if (suitIndex < 0 || !Number.isInteger(rank) || rank < MIN_RANK || rank > MAX_RANK) {
    throw new EngineError('INVALID_CARD', `Not a card: ${suit} ${rank}`);
  }
  return suitIndex * RANKS_PER_SUIT + (rank - MIN_RANK);
}

/** GAME_RULES §1 — the suit of a card id. */
export function suitOf(card: Card): Suit {
  assertCard(card);
  const suit = SUITS.at(Math.floor(card / RANKS_PER_SUIT));
  // Unreachable once the id is valid; kept so the type needs no assertion.
  return suit ?? invalidCard(card);
}

/** GAME_RULES §1 — the rank of a card id (2 … 14, A high). */
export function rankOf(card: Card): Rank {
  assertCard(card);
  return ((card % RANKS_PER_SUIT) + MIN_RANK) as Rank;
}

/** Suit symbols in {@link SUITS} order, and the face-card letters J Q K A (ranks 11–14). */
const SUIT_SYMBOLS = '♣♦♥♠';
const FACE_LETTERS = 'JQKA';

/** A short label for logs and test messages, e.g. `"A♠"`, `"10♥"`. Not for the UI (it localises). */
export function cardLabel(card: Card): string {
  const rank = rankOf(card);
  const rankLabel = rank > 10 ? FACE_LETTERS.charAt(rank - 11) : String(rank);
  return `${rankLabel}${SUIT_SYMBOLS.charAt(SUITS.indexOf(suitOf(card)))}`;
}

/**
 * GAME_RULES §2 — throws unless `deck` is exactly the 52 distinct card ids. Every function that takes
 * a deck calls this first: a duplicated or missing card would silently break the "13 distinct cards
 * per seat" guarantee that the whole fairness story rests on.
 */
export function assertFullDeck(deck: readonly Card[]): void {
  if (deck.length !== DECK_SIZE) {
    throw new EngineError('INVALID_DECK', `A deck has ${DECK_SIZE} cards, got ${deck.length}`);
  }
  const seen = new Set<Card>();
  for (const card of deck) {
    if (!isCard(card) || seen.has(card)) {
      throw new EngineError('INVALID_DECK', `Invalid or duplicated card in deck: ${String(card)}`);
    }
    seen.add(card);
  }
}

/** True when `deck` is exactly the 52 distinct card ids (non-throwing {@link assertFullDeck}). */
export function isFullDeck(deck: readonly unknown[]): deck is Card[] {
  return deck.length === DECK_SIZE && deck.every(isCard) && new Set(deck).size === DECK_SIZE;
}
