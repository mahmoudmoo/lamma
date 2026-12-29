import { type Card, type Seat, type Suit } from '../core/cards';
import { type Hands, seatAfter } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type DealSource } from '../core/fair-deal';
import { playableCards, type TrickPlay, trickWinner } from '../core/trick';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_TARNEEB_RULE_CONFIG } from './config';

import type { TarneebAction, TarneebSeatView } from './round';

/** A repeatable deal source, salt included (test helper). */
export function seededSource(seed: number): DealSource {
  const rng = new SeededRng(seed);
  return {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, () => rng.randomInt(256)),
  };
}

/** The step of a legal move; fails the test with the engine's reason otherwise. */
export function legalStep<T extends object>(outcome: T | EngineError): T {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

/** Asserts that a move was refused with `code` (moves return errors, they do not throw them). */
export function expectRefused(outcome: object, code: EngineErrorCode): void {
  expect(outcome).toBeInstanceOf(EngineError);
  expect((outcome as EngineError).code).toBe(code);
}

export const PASS: TarneebAction = { type: 'PASS' };
export const bid = (tricks: number, trump: Suit): TarneebAction => ({ type: 'BID', tricks, trump });
export const play = (card: Card): TarneebAction => ({ type: 'PLAY_CARD', card });

/** One suit per seat: seat 0 holds the clubs, 1 the diamonds, 2 the hearts, 3 the spades. */
export const ONE_SUIT_EACH = [0, 13, 26, 39].map((first) =>
  Array.from({ length: 13 }, (_, i) => first + i),
) as unknown as Hands;

export const SEATS: readonly Seat[] = [0, 1, 2, 3];

/** A hand-crafted moment of trick play, as seat 0 (partner: seat 2) would see it. */
export interface TarneebPosition {
  readonly hand: readonly Card[];
  readonly trump?: Suit;
  readonly buyer?: Seat;
  readonly trick?: readonly TrickPlay[];
  /** Finished tricks, public: each is its plays in order. */
  readonly played?: readonly (readonly TrickPlay[])[];
}

/** The seat view of a {@link TarneebPosition} and its legal moves. */
export function tarneebPosition(position: TarneebPosition): {
  view: TarneebSeatView;
  legal: TarneebAction[];
} {
  const { hand, trump = 'spades', buyer = 1, trick = [], played = [] } = position;
  const contract = { tricks: 7, trump };
  const status = { passed: true, lastBid: null };
  const view: TarneebSeatView = {
    seat: 0,
    hand,
    config: DEFAULT_TARNEEB_RULE_CONFIG,
    dealer: 3,
    phase: 'PLAYING',
    turn: 0,
    seats: [status, status, status, status],
    highestBid: { seat: buyer, ...contract },
    buyer,
    contract,
    handSizes: [hand.length, hand.length, hand.length, hand.length],
    currentTrick: trick,
    completedTricks: played.map((plays) => ({ plays, winner: trickWinner(plays, trump) })),
    teamTricks: [0, played.length],
  };
  return { view, legal: playableCards(hand, trick).map(play) };
}

/** Plays in order, starting with `leader`. */
export const trickFrom = (leader: Seat, ...cards: readonly Card[]): TrickPlay[] =>
  cards.map((card, i) => ({ seat: seatAfter(leader, i), card }));
