import { SUITS, type Trump } from '../core/cards';

/**
 * GAME_RULES §1 — every trump, ordered **low → high** for breaking equal calls:
 * ♣ < ♦ < ♥ < ♠ < Sans.
 */
export const TRUMPS: readonly Trump[] = Object.freeze([...SUITS, 'sans'] as const);

/** GAME_RULES §3.1 — a call: a number of tricks and a trump (a suit or Sans). */
export interface Bid {
  readonly tricks: number;
  readonly trump: Trump;
}

/** True when `value` is one of the five trumps. */
export function isTrump(value: unknown): value is Trump {
  return TRUMPS.includes(value as Trump);
}

/**
 * GAME_RULES §3.2 — whether `bid` beats `current`: a higher number, or the same number with a higher
 * trump in the §1 order. Anything beats "no call yet".
 */
export function beats(bid: Bid, current: Bid | null): boolean {
  if (current === null) return true;
  if (bid.tricks !== current.tricks) return bid.tricks > current.tricks;
  return TRUMPS.indexOf(bid.trump) > TRUMPS.indexOf(current.trump);
}
