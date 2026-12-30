import { assertFullDeck, type Card, type Hand, isSeat, type Seat, SEAT_COUNT } from './cards';
import { EngineError } from './errors';

/** The four hands of a deal, indexed by seat. */
export type Hands = readonly [Hand, Hand, Hand, Hand];

function assertSeat(seat: Seat): void {
  if (!isSeat(seat)) {
    throw new EngineError('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);
  }
}

/** GAME_RULES §1 — the seat `steps` places on from `seat`, in play order (counter-clockwise). */
export function seatAfter(seat: Seat, steps = 1): Seat {
  assertSeat(seat);
  return ((((seat + steps) % SEAT_COUNT) + SEAT_COUNT) % SEAT_COUNT) as Seat;
}

/** GAME_RULES §1 — the dealer rotates in play order (counter-clockwise) each round. */
export function nextDealer(dealer: Seat): Seat {
  return seatAfter(dealer);
}

/**
 * GAME_RULES §2.3 — deals a shuffled deck one card at a time, in play order, starting with the player
 * after (to the right of) the dealer: deck position `i` goes to seat `dealer + 1 + i (mod 4)`.
 * Each seat ends with 13 cards in the order received.
 *
 * The deck is validated first, so a bug upstream can never produce a hand with a duplicated or
 * missing card. The returned hands are the server's secret state; only one hand is ever sent to its
 * own seat (Engineering Standards §10).
 */
export function deal(deck: readonly Card[], dealer: Seat): Hands {
  assertFullDeck(deck);
  assertSeat(dealer);
  const handOf = (seat: Seat): Hand =>
    deck.filter((_, position) => seatAfter(dealer, 1 + position) === seat);
  return [handOf(0), handOf(1), handOf(2), handOf(3)];
}
