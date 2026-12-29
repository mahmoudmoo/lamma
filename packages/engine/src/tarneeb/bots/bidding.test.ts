import { type Card, type Seat } from '../../core/cards';
import { c, dealWith } from '../../test-utils';
import { DEFAULT_TARNEEB_RULE_CONFIG } from '../config';
import {
  applyTarneebRound,
  createTarneebRound,
  legalTarneebRoundActions,
  type TarneebAction,
  type TarneebRoundState,
  tarneebRoundViewFor,
} from '../round';
import { bid, legalStep, PASS } from '../test-helpers';
import { bestTarneebTrump, decideTarneebBid } from './bidding';

const cards = (suit: Parameters<typeof c>[0], ...ranks: number[]): Card[] =>
  ranks.map((rank) => c(suit, rank));

/** Seven solid spades and two side aces: about nine tricks on its own. */
const STRONG = [
  ...cards('spades', 14, 13, 12, 11, 10, 9, 8),
  ...cards('hearts', 14, 2),
  ...cards('diamonds', 14, 2),
  ...cards('clubs', 3, 2),
];
/** Five hearts to the ace and king and a side ace: enough for a 7, not for more. */
const MEDIUM = [
  ...cards('hearts', 14, 13, 6, 4, 2),
  ...cards('spades', 14, 5, 3),
  ...cards('diamonds', 9, 7, 4),
  ...cards('clubs', 8, 3),
];
/** No honours and no long suit. */
const WEAK = [
  ...cards('spades', 9, 5, 3),
  ...cards('hearts', 8, 6, 4),
  ...cards('diamonds', 10, 7, 4, 2),
  ...cards('clubs', 9, 6, 3),
];

/** Bidding where seat 0 holds `hand`; `before` is what the seats from `first` on did, in order. */
function bidding(hand: readonly Card[], first: Seat, before: readonly TarneebAction[]) {
  const dealer = ((first + 3) % 4) as Seat;
  let state: TarneebRoundState = createTarneebRound(
    dealer,
    dealWith(0, hand),
    DEFAULT_TARNEEB_RULE_CONFIG,
  );
  for (const action of before) {
    if (state.turn === null) throw new Error('The bidding is over');
    state = legalStep(applyTarneebRound(state, state.turn, action)).state;
  }
  expect(state.turn).toBe(0);
  return state;
}

function decide(hand: readonly Card[], first: Seat = 0, before: readonly TarneebAction[] = []) {
  const state = bidding(hand, first, before);
  return decideTarneebBid(tarneebRoundViewFor(state, 0), legalTarneebRoundActions(state, 0));
}

describe('TARNEEB_RULES §3, §8 — what the bot bids', () => {
  it('names its strongest suit, and the higher of two equal suits', () => {
    const view = (hand: readonly Card[]) => tarneebRoundViewFor(bidding(hand, 0, []), 0);
    expect(bestTarneebTrump(view(STRONG)).trump).toBe('spades');
    expect(bestTarneebTrump(view(MEDIUM)).trump).toBe('hearts');
    const equal = [
      ...cards('clubs', 14, 13, 5, 4, 3),
      ...cards('hearts', 14, 13, 5, 4, 3),
      ...cards('spades', 3, 2),
      ...cards('diamonds', 2),
    ];
    expect(bestTarneebTrump(view(equal)).trump).toBe('hearts');
  });

  it('opens with the cheapest bid: a higher number would score no more (§6)', () => {
    expect(decide(STRONG)).toEqual(bid(7, 'spades'));
    expect(decide(MEDIUM)).toEqual(bid(7, 'hearts'));
  });

  it('passes with a weak hand, also as the last to speak with no bid yet (§3.6)', () => {
    expect(decide(WEAK)).toEqual(PASS);
    expect(decide(WEAK, 1, [PASS, PASS, PASS])).toEqual(PASS);
  });

  it('outbids an opponent only as far as its hand is worth', () => {
    expect(decide(STRONG, 3, [bid(8, 'hearts')])).toEqual(bid(8, 'spades'));
    expect(decide(STRONG, 3, [bid(9, 'hearts')])).toEqual(bid(9, 'spades'));
    expect(decide(MEDIUM, 3, [bid(7, 'diamonds')])).toEqual(bid(7, 'hearts'));
    // LAM-69 — never above the hand to stay in.
    expect(decide(MEDIUM, 3, [bid(8, 'diamonds')])).toEqual(PASS);
    expect(decide(STRONG, 3, [bid(12, 'spades')])).toEqual(PASS);
  });

  it('does not raise its partner without a reason (§3.3)', () => {
    expect(decide(STRONG, 2, [bid(7, 'spades'), PASS])).toEqual(PASS);
    expect(decide(MEDIUM, 2, [bid(7, 'clubs'), PASS])).toEqual(PASS);
  });

  it('takes the bid from its partner when its own suit is far better', () => {
    expect(decide(STRONG, 2, [bid(7, 'clubs'), PASS])).toEqual(bid(7, 'spades'));
  });

  it('supports its partner’s suit once an opponent outbids it, if it holds enough', () => {
    const support = [
      ...cards('hearts', 14, 13, 12, 5),
      ...cards('spades', 14, 13, 3),
      ...cards('diamonds', 14, 8, 6, 4, 2),
      ...cards('clubs', 3),
    ];
    const opponentOutbids = [bid(7, 'hearts'), bid(7, 'spades')];
    expect(decide(support, 2, opponentOutbids)).toEqual(bid(8, 'hearts'));
    expect(decide(WEAK, 2, opponentOutbids)).toEqual(PASS);
  });
});
