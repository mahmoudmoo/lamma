import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { EngineError } from './errors';
import { assertRngBound, CryptoRng } from './rng';

describe('GAME_RULES §2.1 — RNG', () => {
  describe('CryptoRng', () => {
    it('returns integers in [0, max)', () => {
      const rng = new CryptoRng();
      for (const max of [1, 2, 13, 52]) {
        for (let i = 0; i < 200; i++) {
          const value = rng.randomInt(max);
          expect(Number.isInteger(value)).toBe(true);
          expect(value).toBeGreaterThanOrEqual(0);
          expect(value).toBeLessThan(max);
        }
      }
    });

    it('reaches every value of a small range', () => {
      const rng = new CryptoRng();
      const seen = new Set<number>();
      for (let i = 0; i < 500; i++) seen.add(rng.randomInt(4));
      expect([...seen].sort()).toEqual([0, 1, 2, 3]);
    });
  });

  describe('SeededRng (tests only)', () => {
    it('is deterministic for a seed and differs across seeds', () => {
      const draw = (seed: number): number[] => {
        const rng = new SeededRng(seed);
        return Array.from({ length: 20 }, () => rng.randomInt(1_000_000));
      };
      expect(draw(42)).toEqual(draw(42));
      expect(draw(42)).not.toEqual(draw(43));
    });

    it('returns integers in [0, max), including bounds that force rejection sampling', () => {
      const rng = new SeededRng(7);
      // 2^47 + 1 rejects about half of the 48-bit draws, which exercises the redraw path.
      for (const max of [1, 52, 2 ** 47 + 1, 2 ** 48 - 1]) {
        for (let i = 0; i < 100; i++) {
          const value = rng.randomInt(max);
          expect(Number.isInteger(value)).toBe(true);
          expect(value).toBeGreaterThanOrEqual(0);
          expect(value).toBeLessThan(max);
        }
      }
    });

    it('produces 32-bit outputs', () => {
      const rng = new SeededRng(1);
      for (let i = 0; i < 100; i++) {
        const value = rng.nextUint32();
        expect(value).toBeGreaterThanOrEqual(0);
        expect(value).toBeLessThan(2 ** 32);
      }
    });
  });

  it.each([0, -1, 1.5, Number.NaN, 2 ** 48])('rejects the bound %p', (bound) => {
    expect(() => {
      assertRngBound(bound);
    }).toThrow(EngineError);
    expectEngineError(() => new CryptoRng().randomInt(bound), 'INVALID_RNG_BOUND');
    expect(() => new SeededRng(1).randomInt(bound)).toThrow(EngineError);
  });
});
