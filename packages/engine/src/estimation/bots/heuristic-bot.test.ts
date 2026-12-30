import { type Card, createDeck, type Seat } from '../../core/cards';
import { deal } from '../../core/deal';
import { shuffle } from '../../core/shuffle';
import { c, dealWith } from '../../test-utils';
import { SeededRng } from '../../testing/seeded-rng';
import { resolveRuleConfig } from '../config';
import {
  apply,
  createRound,
  legalActions,
  type RoundAction,
  type RoundState,
  viewFor,
} from '../round';
import { askedRoundFor, playPosition, roundFor, skipDashQuestion } from './bot-test-helpers';
import { bestTrump, HeuristicBot, isDashCallHand, tricksStillNeeded } from './heuristic-bot';

import type { Rng } from '../../core/rng';

const bot = new HeuristicBot();
const rng = new SeededRng(1);

/** Applies moves in order and returns the state (fails the test on an illegal move). */
function play(state: RoundState, moves: readonly [Seat, RoundAction][]): RoundState {
  let current = state;
  for (const [seat, action] of moves) {
    const outcome = apply(current, seat, action);
    if (!('state' in outcome)) throw new Error(`${outcome.code} at seat ${seat}`);
    current = outcome.state;
  }
  return current;
}

const decide = (state: RoundState, seat: Seat, b: HeuristicBot = bot): RoundAction =>
  b.decide(viewFor(state, seat), legalActions(state, seat), rng);

const card = (action: RoundAction): Card | null =>
  action.type === 'PLAY_CARD' ? action.card : null;

const PASS: RoundAction = { type: 'PASS' };

/** About 8 tricks in spades: a long solid trump suit and two side aces. */
const STRONG = [
  ...[14, 13, 12, 11, 10, 9, 8].map((rank) => c('spades', rank)),
  c('hearts', 14),
  c('diamonds', 14),
  c('clubs', 2),
  c('clubs', 3),
  c('hearts', 2),
  c('diamonds', 2),
];
/** Worth a trick or two, with a long suit (so not a Dash Call hand). */
const MIDDLING = [
  ...[13, 12, 5, 4, 3].map((rank) => c('hearts', rank)),
  ...[9, 8, 7].map((rank) => c('clubs', rank)),
  ...[9, 8, 7].map((rank) => c('diamonds', rank)),
  c('spades', 3),
  c('spades', 2),
];
/** Nothing above a ten and no long suit: safe to promise 0 tricks. */
const DASH_HAND = [
  ...[2, 3, 4, 5].flatMap((rank) => [c('clubs', rank), c('hearts', rank), c('diamonds', rank)]),
  c('spades', 6),
];
/** Two side aces and no clubs. */
const TWO_ACES = [
  c('hearts', 14),
  c('diamonds', 14),
  ...[2, 3, 4, 5, 6].map((rank) => c('hearts', rank)),
  ...[2, 3, 4, 5, 6, 7].map((rank) => c('diamonds', rank)),
];

describe('HeuristicBot — call phase (GAME_RULES §3)', () => {
  it('calls what a strong hand is worth, in its best trump', () => {
    const state = roundFor(0, STRONG);
    expect(bestTrump(viewFor(state, 0)).trump).toBe('spades');
    expect(decide(state, 0)).toEqual({ type: 'CALL', tricks: 8, trump: 'spades' });
  });

  it('passes with a hand below the minimum call', () => {
    expect(decide(roundFor(0, MIDDLING), 0)).toEqual(PASS);
  });

  it('passes rather than overcall its hand', () => {
    const state = play(skipDashQuestion(createRound(2, dealWith(0, STRONG))), [
      [3, { type: 'CALL', tricks: 9, trump: 'sans' }],
    ]);
    expect(decide(state, 0)).toEqual(PASS);
  });

  it('outbids a lower call with its own number', () => {
    const state = play(skipDashQuestion(createRound(2, dealWith(0, STRONG))), [
      [3, { type: 'CALL', tricks: 7, trump: 'clubs' }],
    ]);
    expect(decide(state, 0)).toEqual({ type: 'CALL', tricks: 8, trump: 'spades' });
  });

  it('declares a Dash Call with a hand that cannot win a trick', () => {
    const state = askedRoundFor(0, DASH_HAND);
    expect(isDashCallHand(viewFor(state, 0))).toBe(true);
    expect(decide(state, 0)).toEqual({ type: 'DASH_CALL' });
    expect(decide(askedRoundFor(0, MIDDLING), 0)).toEqual({ type: 'NO_DASH_CALL' });
    expect(isDashCallHand(viewFor(roundFor(0, MIDDLING), 0))).toBe(false);
  });

  it('makes the cheapest call when the dealer must call (§3.6 alternative)', () => {
    const config = resolveRuleConfig({ allPass: 'dealerMustCall' });
    const state = play(skipDashQuestion(createRound(0, dealWith(0, MIDDLING), config)), [
      [1, PASS],
      [2, PASS],
      [3, PASS],
    ]);
    expect(legalActions(state, 0)).not.toContainEqual(PASS);
    expect(decide(state, 0)).toEqual({
      type: 'CALL',
      tricks: 4,
      trump: bestTrump(viewFor(state, 0)).trump,
    });
  });
});

describe('HeuristicBot — estimation (GAME_RULES §4)', () => {
  /** Seat 0 calls 4 clubs and everyone else passes: seats 1, 2, 3 estimate in turn. */
  const afterCall = (seat: Seat, hand: readonly Card[]): RoundState =>
    play(skipDashQuestion(createRound(3, dealWith(seat, hand))), [
      [0, { type: 'CALL', tricks: 4, trump: 'clubs' }],
      [1, PASS],
      [2, PASS],
      [3, PASS],
    ]);

  it('estimates its count of likely tricks', () => {
    expect(decide(afterCall(1, TWO_ACES), 1)).toEqual({ type: 'ESTIMATE', tricks: 2 });
  });

  it('estimates 0 (a Dash) with nothing', () => {
    const nothing = [
      ...[2, 3, 4, 5].flatMap((rank) => [c('hearts', rank), c('diamonds', rank)]),
      ...[2, 3, 4, 5, 6].map((rank) => c('spades', rank)),
    ];
    expect(decide(afterCall(1, nothing), 1)).toEqual({ type: 'ESTIMATE', tricks: 0 });
  });

  it('respects the risk rule: takes the nearest allowed number when its own is forbidden', () => {
    const state = play(afterCall(3, TWO_ACES), [
      [1, { type: 'ESTIMATE', tricks: 4 }],
      [2, { type: 'ESTIMATE', tricks: 3 }],
    ]);
    // 4 + 4 + 3 + 2 = 13 is forbidden for the last estimator (§4.4).
    expect(legalActions(state, 3)).not.toContainEqual({ type: 'ESTIMATE', tricks: 2 });
    expect(decide(state, 3)).toEqual({ type: 'ESTIMATE', tricks: 1 });
  });
});

describe('HeuristicBot — trick play (GAME_RULES §5)', () => {
  it('follows suit, winning as cheaply as possible when it is last and under its target', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 10), c('hearts', 13), c('hearts', 14), c('spades', 2)],
      trick: [
        { seat: 1, card: c('hearts', 12) },
        { seat: 2, card: c('hearts', 3) },
        { seat: 3, card: c('hearts', 4) },
      ],
      estimate: 2,
    });
    expect(legal).toHaveLength(3);
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 13));
  });

  it('ruffs when void in the led suit and under its target', () => {
    const { view, legal } = playPosition({
      hand: [c('spades', 3), c('clubs', 14), c('diamonds', 5)],
      trick: [{ seat: 1, card: c('hearts', 9) }],
      estimate: 1,
    });
    expect(card(bot.decide(view, legal, rng))).toBe(c('spades', 3));
  });

  it('wins with the cheapest card no later seat can beat', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 14), c('hearts', 13), c('hearts', 2)],
      trick: [{ seat: 1, card: c('hearts', 9) }],
      estimate: 1,
      // Every spade (trump) is gone, so nobody can ruff; the ace is ours, so the king holds.
      played: [
        ...[14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2].map((rank) => c('spades', rank)),
        ...[2, 3, 4].map((rank) => c('clubs', rank)),
      ],
    });
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 13));
  });

  it('goes in with its highest winner when no card is sure to hold', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 11), c('hearts', 12), c('hearts', 2)],
      trick: [{ seat: 1, card: c('hearts', 9) }],
      estimate: 1,
    });
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 12));
  });

  it('plays its lowest card when it cannot win the trick', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 5), c('hearts', 3)],
      trick: [{ seat: 1, card: c('hearts', 14) }],
      estimate: 2,
    });
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 3));
  });

  it('ducks with its highest losing card once its target is met', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 5), c('hearts', 8), c('hearts', 11)],
      trick: [{ seat: 1, card: c('hearts', 9) }],
      estimate: 2,
      tricksWon: 2,
    });
    expect(tricksStillNeeded(view)).toBe(0);
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 8));
  });

  it('a Dash Caller keeps losing: lowest side card on lead, lowest when every card wins', () => {
    const lead = playPosition({
      hand: [c('spades', 2), c('hearts', 9), c('clubs', 4)],
      dashCall: true,
    });
    expect(card(bot.decide(lead.view, lead.legal, rng))).toBe(c('clubs', 4));
    const forced = playPosition({
      hand: [c('hearts', 10), c('hearts', 12)],
      trick: [{ seat: 1, card: c('hearts', 2) }],
      dashCall: true,
    });
    expect(card(bot.decide(forced.view, forced.legal, rng))).toBe(c('hearts', 10));
    const last = playPosition({
      hand: [c('hearts', 10), c('hearts', 12)],
      trick: [
        { seat: 1, card: c('hearts', 2) },
        { seat: 2, card: c('hearts', 3) },
        { seat: 3, card: c('hearts', 4) },
      ],
      dashCall: true,
    });
    expect(card(bot.decide(last.view, last.legal, rng))).toBe(c('hearts', 12));
  });

  it('leads a side-suit master when it wants tricks, else a low card', () => {
    const master = playPosition({
      hand: [c('spades', 14), c('hearts', 14), c('clubs', 3)],
      estimate: 2,
    });
    expect(card(bot.decide(master.view, master.legal, rng))).toBe(c('hearts', 14));
    const trumpOnly = playPosition({ hand: [c('spades', 14), c('clubs', 3)], estimate: 2 });
    expect(card(bot.decide(trumpOnly.view, trumpOnly.legal, rng))).toBe(c('spades', 14));
    const none = playPosition({ hand: [c('hearts', 9), c('clubs', 3)], estimate: 2 });
    expect(card(bot.decide(none.view, none.legal, rng))).toBe(c('clubs', 3));
  });

  it('in Sans a master cannot be ruffed, so it wins with the cheapest one', () => {
    const { view, legal } = playPosition({
      hand: [c('hearts', 14), c('hearts', 13)],
      trick: [{ seat: 1, card: c('hearts', 9) }],
      estimate: 1,
      trump: 'sans',
    });
    expect(card(bot.decide(view, legal, rng))).toBe(c('hearts', 13));
  });
});

describe('HeuristicBot — difficulty', () => {
  const fixed = (value: number): Rng => ({ randomInt: (max) => Math.min(value, max - 1) });
  const { view, legal } = playPosition({
    hand: [c('hearts', 5), c('hearts', 8), c('hearts', 11)],
    trick: [{ seat: 1, card: c('hearts', 9) }],
    estimate: 2,
    tricksWon: 2,
  });

  it('easy sometimes plays a random legal card', () => {
    expect(new HeuristicBot('easy').decide(view, legal, fixed(0))).toEqual(legal[0]);
  });

  it('easy otherwise plays like normal, and normal ignores the rng', () => {
    expect(new HeuristicBot('easy').decide(view, legal, fixed(1))).toEqual(
      bot.decide(view, legal, fixed(0)),
    );
  });

  // The first live game: an easy bot first to act called 13 Sans at random from a weak hand,
  // which left every other seat nothing but Pass.
  it('easy never calls or estimates at random, even when the rng says so', () => {
    const always = fixed(0);
    const easy = new HeuristicBot('easy');
    for (const hand of [MIDDLING, STRONG, DASH_HAND]) {
      const state = roundFor(0, hand);
      expect(easy.decide(viewFor(state, 0), legalActions(state, 0), always)).toEqual(
        bot.decide(viewFor(state, 0), legalActions(state, 0), always),
      );
    }
    const estimating = play(skipDashQuestion(createRound(2, dealWith(0, TWO_ACES))), [
      [3, { type: 'CALL', tricks: 5, trump: 'spades' }],
      [0, PASS],
      [1, PASS],
      [2, PASS],
    ]);
    expect(easy.decide(viewFor(estimating, 0), legalActions(estimating, 0), always)).toEqual(
      bot.decide(viewFor(estimating, 0), legalActions(estimating, 0), always),
    );
  });

  it('easy only calls what its hand is worth, over many deals', () => {
    const easy = new HeuristicBot('easy');
    const seeded = new SeededRng(7);
    for (let n = 0; n < 200; n++) {
      const state = skipDashQuestion(createRound(3, deal(shuffle(createDeck(), seeded), 3)));
      const action = easy.decide(viewFor(state, 0), legalActions(state, 0), seeded);
      if (action.type !== 'CALL') continue;
      expect(action.tricks).toBe(Math.round(bestTrump(viewFor(state, 0)).tricks));
    }
  });
});
