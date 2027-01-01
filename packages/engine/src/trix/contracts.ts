import { type Card, cardOf, rankOf, suitOf } from '../core/cards';

import type { TrixRuleConfig } from './config';

/**
 * TRIX_RULES §4, §7 — the games of a kingdom. `COMPLEX` is Trix Complex's combined game: the King of
 * Hearts, the Queens, the Diamonds and the Tricks in one deal.
 */
export type TrixContract = 'KING' | 'QUEENS' | 'DIAMONDS' | 'TRICKS' | 'TRIX' | 'COMPLEX';

/** Every game a {@link TrixContract} can be, in the order the app lists them. */
export const TRIX_CONTRACTS: readonly TrixContract[] = Object.freeze([
  'KING',
  'QUEENS',
  'DIAMONDS',
  'TRICKS',
  'TRIX',
  'COMPLEX',
]);

/** §3.3, §7.1 — the games of one kingdom. */
export function kingdomContracts(config: TrixRuleConfig): readonly TrixContract[] {
  return config.complex
    ? Object.freeze(['COMPLEX', 'TRIX'] as const)
    : Object.freeze(['KING', 'QUEENS', 'DIAMONDS', 'TRICKS', 'TRIX'] as const);
}

/** True when `value` is one of the games. */
export function isTrixContract(value: unknown): value is TrixContract {
  return typeof value === 'string' && (TRIX_CONTRACTS as readonly string[]).includes(value);
}

/** The K♥, the card of the King of Hearts game (§4). */
export const KING_OF_HEARTS: Card = cardOf('hearts', 13);

/** The 7♥: its holder in the first deal is the first king (§3.2). */
export const SEVEN_OF_HEARTS: Card = cardOf('hearts', 7);

/** The four queens, ♣ ♦ ♥ ♠. */
export const QUEENS: readonly Card[] = Object.freeze(
  (['clubs', 'diamonds', 'hearts', 'spades'] as const).map((suit) => cardOf(suit, 12)),
);

/** True for a queen. */
export function isQueen(card: Card): boolean {
  return rankOf(card) === 12;
}

/** True for a diamond. */
export function isDiamond(card: Card): boolean {
  return suitOf(card) === 'diamonds';
}

/** §4 — what each thing taken costs, and what Trix pays by finishing place. */
export const TRIX_POINTS = Object.freeze({
  king: 75,
  queen: 25,
  diamond: 10,
  trick: 15,
  trix: Object.freeze([200, 150, 100, 50] as const),
});

/** §5, §7 — the games played by tricks (everything but Trix). */
export function isTrickContract(contract: TrixContract): boolean {
  return contract !== 'TRIX';
}

/** §6 — the games whose cards may be doubled. */
export function canDouble(contract: TrixContract): boolean {
  return contract === 'KING' || contract === 'QUEENS' || contract === 'COMPLEX';
}

/** §6.1 — the cards of `hand` its holder may double in `contract`. */
export function doublableCards(hand: readonly Card[], contract: TrixContract): Card[] {
  const king = contract === 'KING' || contract === 'COMPLEX';
  const queens = contract === 'QUEENS' || contract === 'COMPLEX';
  return hand.filter((card) => (king && card === KING_OF_HEARTS) || (queens && isQueen(card)));
}
