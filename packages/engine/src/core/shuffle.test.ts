import { array, assert, integer, property } from 'fast-check';

import { SeededRng } from '../testing/seeded-rng';
import { createDeck, DECK_SIZE } from './cards';
import { type Rng } from './rng';
import { shuffle } from './shuffle';

/**
 * χ² critical value for 51 degrees of freedom at p = 0.001 (upper tail). Standard tables give
 * 86.66 for df = 50 and 99.61 for df = 60; df = 51 is 87.97 (Wilson–Hilferty agrees to 0.1).
 */
const CHI2_CRITICAL_DF51_P001 = 87.97;

const SHUFFLES = 100_000;
const SEED = 20_261_218;

/** χ² statistic of each card's distribution over the 52 deck positions after `runs` shuffles. */
function chiSquaredPerCard(runs: number, shuffleOnce: (deck: number[]) => number[]): number[] {
  // Key: card × 52 + position → how often that card landed there.
  const counts = new Map<number, number>();
  const deck = createDeck();
  for (let run = 0; run < runs; run++) {
    shuffleOnce(deck).forEach((card, position) => {
      const key = card * DECK_SIZE + position;
      counts.set(key, (counts.get(key) ?? 0) + 1);
    });
  }
  const expected = runs / DECK_SIZE;
  return deck.map((card) =>
    deck.reduce((sum, position) => {
      const observed = counts.get(card * DECK_SIZE + position) ?? 0;
      return sum + (observed - expected) ** 2 / expected;
    }, 0),
  );
}

describe('GAME_RULES §2.1 — Fisher–Yates shuffle', () => {
  it('returns a permutation of the deck and leaves the input untouched', () => {
    const deck = createDeck();
    const shuffled = shuffle(deck, new SeededRng(1));
    expect(deck).toEqual(createDeck());
    expect([...shuffled].sort((a, b) => a - b)).toEqual(deck);
    expect(shuffled).not.toEqual(deck);
  });

  it('draws each pick from exactly the remaining items: bounds 52, 51, … 2', () => {
    const bounds: number[] = [];
    const recordingRng: Rng = {
      randomInt: (max) => {
        bounds.push(max);
        return 0;
      },
    };
    shuffle(createDeck(), recordingRng);
    expect(bounds).toEqual(Array.from({ length: 51 }, (_, k) => 52 - k));
  });

  it('handles empty and single-item input', () => {
    expect(shuffle([], new SeededRng(1))).toEqual([]);
    expect(shuffle(['x'], new SeededRng(1))).toEqual(['x']);
  });

  it('is reproducible for a seed (tests and replays), different across seeds', () => {
    const deck = createDeck();
    expect(shuffle(deck, new SeededRng(5))).toEqual(shuffle(deck, new SeededRng(5)));
    expect(shuffle(deck, new SeededRng(5))).not.toEqual(shuffle(deck, new SeededRng(6)));
  });

  it('property: any input and any seed gives a permutation of the input', () => {
    assert(
      property(array(integer()), integer(), (items, seed) => {
        const shuffled = shuffle(items, new SeededRng(seed));
        const sort = (xs: number[]): number[] => [...xs].sort((a, b) => a - b);
        return shuffled.length === items.length && sort(shuffled).join() === sort(items).join();
      }),
    );
  });

  it('property: a shuffled deck always holds 52 unique cards', () => {
    assert(
      property(integer(), (seed) => {
        const shuffled = shuffle(createDeck(), new SeededRng(seed));
        return shuffled.length === DECK_SIZE && new Set(shuffled).size === DECK_SIZE;
      }),
    );
  });

  describe('statistical fairness (Engineering Standards §7)', () => {
    it(`places every card uniformly over the 52 positions across ${SHUFFLES} seeded shuffles (χ², p > 0.001)`, () => {
      const rng = new SeededRng(SEED);
      const chi2 = chiSquaredPerCard(SHUFFLES, (deck) => shuffle(deck, rng));
      expect(Math.max(...chi2)).toBeLessThan(CHI2_CRITICAL_DF51_P001);
    }, 20_000);

    it('is sensitive enough to catch a classic biased shuffle (sort with a random comparator)', () => {
      const rng = new SeededRng(SEED);
      const biased = (deck: number[]): number[] => [...deck].sort(() => rng.randomInt(3) - 1);
      const chi2 = chiSquaredPerCard(SHUFFLES, biased);
      expect(Math.max(...chi2)).toBeGreaterThan(CHI2_CRITICAL_DF51_P001);
    }, 20_000);
  });
});
