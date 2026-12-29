import { assertFullDeck, type Card, type Hand } from './cards';
import { verifyDeck } from './commitment';
import { EngineError } from './errors';

import type { DeckReveal } from './fair-deal';
import type { CompletedTrick, TrickPlay } from './trick';

/** Rejects a saved match: every game answers a bad snapshot with the same typed error. */
export function invalidSnapshot(message: string): never {
  throw new EngineError('INVALID_SNAPSHOT', message);
}

/** True for a plain JSON object (not null, not an array). */
export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** Freezes JSON-like data all the way down and returns it. */
export function deepFreeze<T>(value: T): T {
  if (typeof value === 'object' && value !== null) {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

/** Where the 52 cards of a trick-taking round can be. */
export interface RoundCards {
  readonly hands: readonly Hand[];
  readonly completedTricks: readonly CompletedTrick[];
  readonly currentTrick: readonly TrickPlay[];
}

/**
 * GAME_RULES §2 — throws `INVALID_SNAPSHOT` unless the saved deal still matches its commitment and
 * the round still holds exactly the 52 cards of one deck.
 *
 * Threat: a corrupted or hand-edited row must not resume as a playable match. A duplicated or
 * missing card, or a deal that no longer matches its published commitment, would silently cheat a
 * player.
 */
export function assertDealIntact(deal: DeckReveal, round: RoundCards): void {
  if (!verifyDeck(deal.deckOrder, deal.salt, deal.commitment)) {
    invalidSnapshot('The deal does not match its commitment');
  }
  try {
    const cards: Card[] = [
      ...round.hands.flat(),
      ...round.completedTricks.flatMap((trick) => trick.plays.map((play) => play.card)),
      ...round.currentTrick.map((play) => play.card),
    ];
    assertFullDeck(cards);
  } catch {
    invalidSnapshot('The round does not hold exactly the 52 cards of one deck');
  }
}
