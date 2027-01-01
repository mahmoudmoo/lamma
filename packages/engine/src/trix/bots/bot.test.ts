import { type Card } from '../../core/cards';
import { type TrickPlay } from '../../core/trick';
import { c, expectEngineError } from '../../test-utils';
import { SeededRng } from '../../testing/seeded-rng';
import { KING_OF_HEARTS, QUEENS, type TrixContract } from '../contracts';
import {
  legalTrixRoundActions,
  type TrixRoundState,
  trixRoundViewFor,
  type TrixSeatView,
} from '../round';
import { choose, COMPLEX, double, moves, ONE_SUIT_EACH, roundOf } from '../test-helpers';
import { chooseLayoutCard, chooseTrixCard, contractRisk, decideTrixBot } from './bot';

const rng = () => new SeededRng(1);

/** Seat 0's view of a trick game, with `trick` on the table. */
function viewOf(hand: Card[], contract: TrixContract, trick: TrickPlay[] = []): TrixSeatView {
  const base = trixRoundViewFor(roundOf(ONE_SUIT_EACH), 0);
  return { ...base, hand, contract, phase: 'PLAYING', currentTrick: trick };
}

describe('TRIX_RULES §9 — the Trix bot', () => {
  it('weighs each game by what it would cost the hand', () => {
    const risky = [KING_OF_HEARTS, c('hearts', 14), c('spades', 14), c('spades', 13)];
    expect(contractRisk(risky, 'KING')).toBe(75);
    expect(contractRisk([KING_OF_HEARTS, ...[2, 3, 4].map((r) => c('hearts', r))], 'KING')).toBe(
      30,
    );
    expect(contractRisk([c('clubs', 2)], 'KING')).toBe(10);
    expect(contractRisk([QUEENS[0] ?? 0], 'QUEENS')).toBe(35);
    expect(contractRisk(risky, 'TRICKS')).toBe(60);
    expect(contractRisk([c('diamonds', 14)], 'DIAMONDS')).toBe(30);
    expect(contractRisk([c('clubs', 11)], 'TRIX')).toBe(-90);
    expect(contractRisk(risky, 'COMPLEX')).toBeGreaterThan(contractRisk(risky, 'KING'));
  });

  it('as king picks the cheapest game left; easy picks at random', () => {
    const round = roundOf(ONE_SUIT_EACH, { king: 2 });
    const view = trixRoundViewFor(round, 2);
    const legal = legalTrixRoundActions(round, 2);
    expect(decideTrixBot(view, legal, 'normal', rng())).toEqual(choose('TRIX'));
    expect(legal).toContainEqual(decideTrixBot(view, legal, 'easy', rng()));
  });

  it('doubles only a card it can keep safe, and never at easy', () => {
    const round = moves(
      roundOf(ONE_SUIT_EACH, { king: 2, config: COMPLEX }),
      choose('COMPLEX'),
    ).state;
    const view = trixRoundViewFor(round, 2);
    const legal = legalTrixRoundActions(round, 2);
    // Seat 2 holds every heart: the K♥ and Q♥ are safe behind eleven low hearts.
    expect(decideTrixBot(view, legal, 'normal', rng())).toEqual(
      double(QUEENS[2] ?? 0, KING_OF_HEARTS),
    );
    expect(decideTrixBot(view, legal, 'easy', rng())).toEqual(double());
  });

  it('leads low, avoiding penalty cards', () => {
    const hand = [c('diamonds', 2), c('clubs', 5), c('clubs', 9)];
    expect(chooseTrixCard(viewOf(hand, 'DIAMONDS'), hand, 'DIAMONDS')).toBe(c('clubs', 5));
    expect(
      chooseTrixCard(viewOf([c('diamonds', 3)], 'DIAMONDS'), [c('diamonds', 3)], 'DIAMONDS'),
    ).toBe(c('diamonds', 3));
  });

  it('ducks under the winning card with its highest loser', () => {
    const trick = [{ seat: 3 as const, card: c('clubs', 10) }];
    const hand = [c('clubs', 4), c('clubs', 8), c('clubs', 13)];
    expect(chooseTrixCard(viewOf(hand, 'TRICKS', trick), hand, 'TRICKS')).toBe(c('clubs', 8));
  });

  it('throws away a penalty card, or its highest, when out of the led suit', () => {
    const trick = [{ seat: 3 as const, card: c('clubs', 10) }];
    const hand = [QUEENS[3] ?? 0, c('hearts', 14), c('diamonds', 2)];
    expect(chooseTrixCard(viewOf(hand, 'QUEENS', trick), hand, 'QUEENS')).toBe(QUEENS[3]);
    expect(chooseTrixCard(viewOf(hand, 'TRICKS', trick), hand, 'TRICKS')).toBe(c('hearts', 14));
  });

  it('takes a harmless last trick with its highest card, else with its lowest', () => {
    const trick = [
      { seat: 1 as const, card: c('clubs', 2) },
      { seat: 2 as const, card: c('clubs', 3) },
      { seat: 3 as const, card: c('clubs', 4) },
    ];
    const hand = [c('clubs', 9), c('clubs', 14)];
    expect(chooseTrixCard(viewOf(hand, 'DIAMONDS', trick), hand, 'DIAMONDS')).toBe(c('clubs', 14));
    expect(chooseTrixCard(viewOf(hand, 'TRICKS', trick), hand, 'TRICKS')).toBe(c('clubs', 9));
    expect(chooseTrixCard(viewOf(hand, 'KING', trick.slice(0, 2)), hand, 'KING')).toBe(
      c('clubs', 9),
    );
  });

  it('in the layout, plays the card that leads on to more of its own', () => {
    const round = moves(roundOf(ONE_SUIT_EACH), choose('TRIX')).state;
    const view = trixRoundViewFor(round, 0);
    expect(chooseLayoutCard(view, [c('clubs', 11)])).toBe(c('clubs', 11));
    const rows: TrixRoundState['rows'] = [{ low: 11, high: 11 }, null, null, null];
    const later = {
      ...view,
      rows,
      hand: [c('clubs', 10), c('clubs', 12), c('clubs', 13), c('clubs', 14)],
    };
    expect(chooseLayoutCard(later, [c('clubs', 10), c('clubs', 12)])).toBe(c('clubs', 12));
    expect(chooseLayoutCard(later, [c('clubs', 9)])).toBe(c('clubs', 9));
  });

  it('plays a whole layout and trick round legally, at both levels', () => {
    for (const level of ['easy', 'normal'] as const) {
      for (const game of ['TRIX', 'TRICKS'] as const) {
        let round = moves(roundOf(ONE_SUIT_EACH), choose(game)).state;
        const random = rng();
        while (round.phase !== 'ENDED') {
          const seat = round.turn ?? 0;
          const legal = legalTrixRoundActions(round, seat);
          const action = decideTrixBot(trixRoundViewFor(round, seat), legal, level, random);
          expect(legal).toContainEqual(action);
          round = moves(round, action).state;
        }
      }
    }
  });

  it('refuses a state with hands in it, and a seat with no legal move', () => {
    const round = roundOf(ONE_SUIT_EACH);
    expectEngineError(
      () => decideTrixBot(round as unknown as TrixSeatView, [choose('KING')], 'normal', rng()),
      'INVALID_BOT_INPUT',
    );
    expectEngineError(
      () => decideTrixBot(trixRoundViewFor(round, 0), [], 'normal', rng()),
      'INVALID_BOT_INPUT',
    );
  });
});
