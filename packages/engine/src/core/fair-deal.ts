import { type Card, createDeck, type Seat } from './cards';
import { commitDeck } from './commitment';
import { deal, type Hands } from './deal';
import { shuffle } from './shuffle';

import type { Rng } from './rng';

/**
 * GAME_RULES §2 — a deal's secret: the deck order and salt behind the published commitment.
 * Server-only until the round ends; then it is revealed as is (§2.4).
 */
export interface DeckReveal {
  readonly commitment: string;
  readonly deckOrder: readonly Card[];
  readonly salt: string;
}

/** Randomness a new deal needs. Production: `CryptoRng` and the default `crypto.randomBytes` salt. */
export interface DealSource {
  readonly rng: Rng;
  /** Salt bytes for the commitment (§2.2); `crypto.randomBytes` when omitted. */
  readonly saltSource?: (size: number) => Uint8Array;
}

/** A dealt round, before any move. Both parts are server secrets. */
export interface FairDeal {
  readonly hands: Hands;
  readonly reveal: DeckReveal;
}

/**
 * GAME_RULES §2 — the one way every game deals: shuffle with the injected RNG, commit to the order,
 * then deal 13 each. The commitment exists before any hand does, so a game cannot deal first and
 * publish a hash that suits the hands.
 */
export function fairDeal(dealer: Seat, source: DealSource): FairDeal {
  const deckOrder = shuffle(createDeck(), source.rng);
  const { commitment, salt } = commitDeck(deckOrder, source.saltSource);
  return {
    hands: deal(deckOrder, dealer),
    reveal: Object.freeze({ commitment, deckOrder: Object.freeze(deckOrder), salt }),
  };
}
