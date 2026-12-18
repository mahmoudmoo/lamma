import { randomInt } from 'node:crypto';

import { EngineError } from './errors';

/**
 * The only source of randomness the engine uses. It is injected (never imported) so production code
 * runs on {@link CryptoRng} while tests and simulations run on a seeded generator and stay
 * reproducible (Engineering Standards §7).
 */
export interface Rng {
  /** A uniformly distributed integer in `[0, maxExclusive)`. `maxExclusive` is an integer ≥ 1. */
  randomInt(maxExclusive: number): number;
}

/** Largest bound `crypto.randomInt` accepts (its range must be < 2^48). */
const MAX_BOUND = 2 ** 48 - 1;

/** Validates an {@link Rng.randomInt} bound; shared by every implementation so they fail alike. */
export function assertRngBound(maxExclusive: number): void {
  if (!Number.isSafeInteger(maxExclusive) || maxExclusive < 1 || maxExclusive > MAX_BOUND) {
    throw new EngineError(
      'INVALID_RNG_BOUND',
      `randomInt bound must be an integer in [1, 2^48), got ${String(maxExclusive)}`,
    );
  }
}

/**
 * GAME_RULES §2.1 — production RNG backed by Node's CSPRNG (`crypto.randomInt`, which is unbiased).
 * Threat: a predictable generator (the built-in non-crypto PRNG, a time seed) would let anyone who observes a few
 * deals reconstruct its state and predict every hand at the table. A CSPRNG makes that infeasible.
 */
export class CryptoRng implements Rng {
  public randomInt(maxExclusive: number): number {
    assertRngBound(maxExclusive);
    return randomInt(maxExclusive);
  }
}
