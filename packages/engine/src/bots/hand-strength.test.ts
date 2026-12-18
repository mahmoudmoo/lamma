import { c } from './bot-test-helpers';
import { expectedTricks, ranksIn } from './hand-strength';

describe('expectedTricks (GAME_RULES §8 card counting)', () => {
  it('counts a long, solid trump suit and side aces', () => {
    const hand = [
      ...[14, 13, 12, 11, 10, 9, 8].map((rank) => c('spades', rank)),
      c('hearts', 14),
      c('diamonds', 14),
      c('clubs', 2),
      c('clubs', 3),
      c('hearts', 2),
      c('diamonds', 2),
    ];
    expect(expectedTricks(hand, 'spades')).toBeGreaterThanOrEqual(8);
    expect(expectedTricks(hand, 'spades')).toBeGreaterThan(expectedTricks(hand, 'clubs'));
  });

  it('gives a hand of low cards almost nothing', () => {
    const hand = [2, 3, 4, 5].flatMap((rank) => [
      c('clubs', rank),
      c('hearts', rank),
      c('diamonds', rank),
    ]);
    expect(expectedTricks([...hand, c('spades', 6)], 'sans')).toBeLessThan(0.5);
  });

  it('values kings by protection and queens by length', () => {
    const bareKing = expectedTricks([c('hearts', 13)], 'sans');
    const guardedKing = expectedTricks([c('hearts', 13), c('hearts', 2)], 'sans');
    const aceKing = expectedTricks([c('hearts', 14), c('hearts', 13)], 'sans');
    expect(bareKing).toBeLessThan(guardedKing);
    expect(guardedKing).toBeLessThan(aceKing);
    const queens = [
      [c('hearts', 12), c('hearts', 3), c('hearts', 2)],
      [c('hearts', 13), c('hearts', 12), c('hearts', 2)],
      [c('hearts', 14), c('hearts', 13), c('hearts', 12)],
    ].map((hand) => expectedTricks(hand, 'sans'));
    expect(queens[0]).toBeGreaterThan(0);
    expect(queens[1]).toBeGreaterThan(queens[0] ?? 0);
    expect(queens[2]).toBeGreaterThan(queens[1] ?? 0);
    expect(
      expectedTricks([c('hearts', 12), c('hearts', 3), c('hearts', 2)], 'hearts'),
    ).toBeGreaterThan(queens[0] ?? 0);
  });

  it('discounts the ace of a very long side suit and adds its long cards in Sans', () => {
    const long = [14, 9, 8, 7, 6, 5, 4].map((rank) => c('hearts', rank));
    expect(expectedTricks(long, 'spades')).toBeCloseTo(0.8);
    expect(expectedTricks(long, 'sans')).toBeCloseTo(0.8 + 3 * 0.6);
  });

  it('adds ruffs for voids and short suits when there are spare trumps', () => {
    const trumps = [4, 3, 2].map((rank) => c('spades', rank));
    const hearts = (n: number) => [9, 8, 7, 6, 5].slice(0, n).map((rank) => c('hearts', rank));
    const diamonds = (n: number) => [9, 8, 7, 6, 5].slice(0, n).map((rank) => c('diamonds', rank));
    const withVoid = [...trumps, ...hearts(5), ...diamonds(5)];
    const singleton = [...trumps, c('clubs', 9), ...hearts(5), ...diamonds(4)];
    const doubleton = [...trumps, c('clubs', 9), c('clubs', 8), ...hearts(4), ...diamonds(4)];
    expect(expectedTricks(withVoid, 'spades')).toBeCloseTo(0.85);
    expect(expectedTricks(singleton, 'spades')).toBeCloseTo(0.6 * 0.85);
    expect(expectedTricks(doubleton, 'spades')).toBeCloseTo(0.25 * 0.85);
    expect(expectedTricks(withVoid, 'spades', 0.5)).toBeCloseTo(0.425);
    // No spare trumps (all of them are honours): no ruffs counted.
    expect(expectedTricks([c('spades', 14), ...hearts(5), ...diamonds(5)], 'spades')).toBeCloseTo(
      1,
    );
  });

  it('prefers trump length over ruffs when it is worth more, and never expects more than 13', () => {
    const all = [14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2].map((rank) => c('spades', rank));
    expect(expectedTricks(all, 'spades')).toBeCloseTo(1 + 0.9 + 0.75 + 10 * 0.9);
    expect(expectedTricks(all, 'spades', 2)).toBe(13);
  });

  it('lists a suit highest first', () => {
    expect(ranksIn([c('clubs', 3), c('hearts', 9), c('clubs', 12)], 'clubs')).toEqual([12, 3]);
  });
});
