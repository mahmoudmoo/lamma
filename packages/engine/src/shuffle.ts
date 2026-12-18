import type { Rng } from './rng';

/**
 * GAME_RULES §2.1 — Fisher–Yates shuffle (the original "strike-out" form): repeatedly move a
 * uniformly chosen item from the remaining pool to the output. Returns a new array; the input is
 * untouched.
 *
 * Fairness: step k draws from exactly the k remaining items, so with an unbiased `rng.randomInt`
 * every one of the n! orders has probability 1/n!. The classic mistakes this avoids are sorting with
 * a random comparator and swapping with an index drawn from the whole range — both are biased
 * (n^n outcomes do not divide evenly into n! orders); the χ² test in `shuffle.test.ts` catches them.
 * Splicing is O(n²), which is nothing for 52 cards and keeps the code free of index arithmetic.
 */
export function shuffle<T>(items: readonly T[], rng: Rng): T[] {
  const pool = [...items];
  const result: T[] = [];
  while (pool.length > 1) {
    result.push(...pool.splice(rng.randomInt(pool.length), 1));
  }
  result.push(...pool);
  return result;
}
