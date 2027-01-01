import { type Card, type Seat } from '../core/cards';
import { type CompletedTrick } from '../core/trick';
import { c } from '../test-utils';
import { KING_OF_HEARTS, QUEENS, type TrixContract } from './contracts';
import { scoreTrixRound } from './scoring';

/** A trick led by `leader`, the cards in play order, taken by `winner`. */
const trick = (leader: Seat, winner: Seat, ...cards: Card[]): CompletedTrick => ({
  plays: cards.map((card, i) => ({ seat: ((leader + i) % 4) as Seat, card })),
  winner,
});

const score = (
  contract: TrixContract,
  tricks: CompletedTrick[],
  doubles: { seat: Seat; card: Card }[] = [],
  finished: Seat[] = [],
) => scoreTrixRound({ contract, completedTricks: tricks, doubles, finished });

const KING_TRICK = (leader: Seat, winner: Seat) =>
  trick(leader, winner, c('spades', 2), c('spades', 3), KING_OF_HEARTS, c('spades', 14));

describe('TRIX_RULES §4 — plain scores', () => {
  it('costs the taker of the K♥ 75', () => {
    expect(score('KING', [KING_TRICK(0, 3)])).toEqual([0, 0, 0, -75]);
  });

  it('costs 25 a queen, 10 a diamond and 15 a trick', () => {
    const queens = trick(0, 1, QUEENS[0] ?? 0, QUEENS[1] ?? 0, c('clubs', 2), c('clubs', 3));
    expect(score('QUEENS', [queens])).toEqual([0, -50, 0, 0]);
    const diamonds = trick(
      0,
      2,
      c('diamonds', 2),
      c('diamonds', 3),
      c('diamonds', 4),
      c('clubs', 2),
    );
    expect(score('DIAMONDS', [diamonds])).toEqual([0, 0, -30, 0]);
    expect(score('TRICKS', [diamonds, queens])).toEqual([0, -15, -15, 0]);
  });

  it('pays Trix by finishing place', () => {
    expect(score('TRIX', [], [], [2, 0, 3, 1])).toEqual([150, 50, 200, 100]);
  });

  it('§7 scores everything of the four games together in Complex', () => {
    const one = trick(0, 1, KING_OF_HEARTS, QUEENS[1] ?? 0, c('diamonds', 2), c('clubs', 2));
    // −75 K♥, −25 Q♦, −10 Q♦ and −10 2♦, −15 the trick.
    expect(score('COMPLEX', [one])).toEqual([0, -135, 0, 0]);
  });
});

describe('TRIX_RULES §6 — doubled cards', () => {
  it('doubles the cost for another taker, and pays the doubler half of it', () => {
    expect(score('KING', [KING_TRICK(0, 3)], [{ seat: 2, card: KING_OF_HEARTS }])).toEqual([
      0, 0, 75, -150,
    ]);
  });

  it('costs the doubler only the plain value when they led the trick and took their own card', () => {
    expect(score('KING', [KING_TRICK(1, 1)], [{ seat: 1, card: KING_OF_HEARTS }])).toEqual([
      0, -75, 0, 0,
    ]);
  });

  it('costs the doubler double when another led, and pays that leader, not the king', () => {
    expect(score('KING', [KING_TRICK(0, 2)], [{ seat: 2, card: KING_OF_HEARTS }])).toEqual([
      75, 0, -150, 0,
    ]);
  });

  it('works the same for each queen', () => {
    const queen = QUEENS[3] ?? 0;
    const tricks = [trick(3, 3, queen, c('clubs', 2), c('clubs', 3), c('clubs', 4))];
    expect(score('QUEENS', tricks, [{ seat: 3, card: queen }])).toEqual([0, 0, 0, -25]);
    expect(score('QUEENS', tricks, [{ seat: 0, card: queen }])).toEqual([25, 0, 0, -50]);
    const led = [trick(1, 3, c('spades', 2), c('spades', 3), queen, c('spades', 4))];
    expect(score('QUEENS', led, [{ seat: 3, card: queen }])).toEqual([0, 25, 0, -50]);
  });

  it('scores nothing for a doubled card nobody took', () => {
    expect(score('KING', [], [{ seat: 0, card: KING_OF_HEARTS }])).toEqual([0, 0, 0, 0]);
  });
});
