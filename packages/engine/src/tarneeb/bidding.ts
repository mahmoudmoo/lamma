import { HAND_SIZE, type Suit, SUITS } from '../core/cards';

/** TARNEEB_RULES §3.1 — the highest number that can be bid: every trick of the round. */
export const MAX_TARNEEB_BID = HAND_SIZE;

/** TARNEEB_RULES §3.1 — a bid: the tricks the team will take and the trump suit (§4.2: no Sans). */
export interface TarneebBid {
  readonly tricks: number;
  readonly trump: Suit;
}

/** True when `value` is one of the four suits. */
export function isTarneebTrump(value: unknown): value is Suit {
  return SUITS.includes(value as Suit);
}

/**
 * TARNEEB_RULES §3.2 — whether `bid` beats `current`: a higher number with any suit, or the same
 * number with a higher suit (§1: ♠ > ♥ > ♦ > ♣). Anything beats "no bid yet".
 */
export function beatsTarneebBid(bid: TarneebBid, current: TarneebBid | null): boolean {
  if (current === null) return true;
  if (bid.tricks !== current.tricks) return bid.tricks > current.tricks;
  return SUITS.indexOf(bid.trump) > SUITS.indexOf(current.trump);
}

/** TARNEEB_RULES §3.4 — `13 ♠`, the one bid nothing can beat. */
export function isUnbeatableBid(bid: TarneebBid): boolean {
  return bid.tricks === MAX_TARNEEB_BID && bid.trump === SUITS.at(-1);
}
