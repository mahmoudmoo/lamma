import { type Card, type Hand, rankOf, type Seat, SEAT_COUNT, suitOf, type Trump } from './cards';
import { EngineError } from './errors';

/** One card on the table: who played it. */
export interface TrickPlay {
  readonly seat: Seat;
  readonly card: Card;
}

/** A finished trick: the four plays in the order they were made, and who took it. */
export interface CompletedTrick {
  readonly plays: readonly TrickPlay[];
  readonly winner: Seat;
}

/**
 * GAME_RULES §5.3 — who takes a trick: the highest trump played, or, if none, the highest card of the
 * led suit (the first play). In a Sans round there is no trump. Cards of any other suit never win.
 * Works on a partial trick too (the seat currently winning it), so the UI and bots can use it.
 */
export function trickWinner(plays: readonly TrickPlay[], trump: Trump): Seat {
  const [lead] = plays;
  if (lead === undefined || plays.length > SEAT_COUNT) {
    throw new EngineError(
      'INVALID_ACTION',
      `A trick has 1–${SEAT_COUNT} plays, got ${plays.length}`,
    );
  }
  const ledSuit = suitOf(lead.card);
  // A trump beats every non-trump; inside the same suit the higher rank wins (A high, §1).
  const strength = (card: Card): number => {
    const suit = suitOf(card);
    if (suit === trump) return 200 + rankOf(card);
    if (suit === ledSuit) return 100 + rankOf(card);
    return 0;
  };
  let best = lead;
  for (const play of plays) if (strength(play.card) > strength(best.card)) best = play;
  return best.seat;
}

/**
 * GAME_RULES §5.2 — the cards of `hand` that may be played on `trick`: any card when leading, else
 * the cards of the led suit, or any card when the seat has none of it.
 */
export function playableCards(hand: Hand, trick: readonly TrickPlay[]): Card[] {
  const [lead] = trick;
  if (lead === undefined) return [...hand];
  const ledSuit = suitOf(lead.card);
  const following = hand.filter((card) => suitOf(card) === ledSuit);
  return following.length > 0 ? following : [...hand];
}
