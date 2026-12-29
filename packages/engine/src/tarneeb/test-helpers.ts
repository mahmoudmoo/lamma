import { type Card, type Seat, type Suit } from '../core/cards';
import { type Hands } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type DealSource } from '../core/fair-deal';
import { SeededRng } from '../testing/seeded-rng';

import type { TarneebAction } from './round';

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
