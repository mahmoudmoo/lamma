import { type Card, rankOf, type Suit, suitOf, type Trump } from './cards';

/**
 * Suit order of a hand on screen: alternating colours (♠ ♥ ♣ ♦) so neighbouring suits are easy
 * to tell apart. This is presentation only; the rules order (§1) lives in `SUITS`.
 */
export const DISPLAY_SUIT_ORDER: readonly Suit[] = ['spades', 'hearts', 'clubs', 'diamonds'];

/**
 * GAME_RULES §1 — sorts a hand for display: grouped by suit, high → low inside a suit (A K Q … 2).
 * When the trump is known (§3.5) and is a suit, that suit is moved to the front; Sans or an unknown
 * trump keeps {@link DISPLAY_SUIT_ORDER}. Returns a new array.
 */
export function sortHand(cards: readonly Card[], trump?: Trump): Card[] {
  const suitOrder =
    trump === undefined || trump === 'sans'
      ? DISPLAY_SUIT_ORDER
      : [trump, ...DISPLAY_SUIT_ORDER.filter((suit) => suit !== trump)];
  return [...cards].sort(
    (x, y) => suitOrder.indexOf(suitOf(x)) - suitOrder.indexOf(suitOf(y)) || rankOf(y) - rankOf(x),
  );
}
