import { assertRngBound, type Rng } from '../core/rng';

const TWO_POW_32 = 2 ** 32;
const TWO_POW_48 = 2 ** 48;

/**
 * Deterministic {@link Rng} for tests, simulations and bot replays — **never** for real deals: anyone
 * who knows the seed knows every card. It is deliberately not exported from the production entry
 * (`@lamma/engine`), only from `@lamma/engine/testing`.
 *
 * Algorithm: SFC32 (Chris Doty-Humphrey's Small Fast Counting generator, passes PractRand), seeded
 * through SplitMix32 so nearby seeds give unrelated streams. Bounded draws use rejection sampling on
 * 48 bits so every value in the range is exactly equally likely (no modulo bias) — the χ² fairness
 * test relies on that.
 */
export class SeededRng implements Rng {
  private a: number;
  private b: number;
  private c: number;
  private d: number;

  public constructor(seed: number) {
    let state = seed >>> 0;
    const splitMix32 = (): number => {
      state = (state + 0x9e3779b9) >>> 0;
      let z = state;
      z = Math.imul(z ^ (z >>> 16), 0x85ebca6b) >>> 0;
      z = Math.imul(z ^ (z >>> 13), 0xc2b2ae35) >>> 0;
      return (z ^ (z >>> 16)) >>> 0;
    };
    this.a = splitMix32();
    this.b = splitMix32();
    this.c = splitMix32();
    this.d = splitMix32();
    // Warm-up: discard the first outputs, as the SFC reference implementation does.
    for (let i = 0; i < 12; i++) this.nextUint32();
  }

  /** The next raw 32-bit output of SFC32. */
  public nextUint32(): number {
    const t = (((this.a + this.b) >>> 0) + this.d) >>> 0;
    this.d = (this.d + 1) >>> 0;
    this.a = this.b ^ (this.b >>> 9);
    this.b = (this.c + (this.c << 3)) >>> 0;
    this.c = ((this.c << 21) | (this.c >>> 11)) >>> 0;
    this.c = (this.c + t) >>> 0;
    return t;
  }

  public randomInt(maxExclusive: number): number {
    assertRngBound(maxExclusive);
    // Largest multiple of maxExclusive below 2^48: values at or above it are redrawn.
    const limit = TWO_POW_48 - (TWO_POW_48 % maxExclusive);
    for (;;) {
      const value = (this.nextUint32() & 0xffff) * TWO_POW_32 + this.nextUint32();
      if (value < limit) return value % maxExclusive;
    }
  }
}
