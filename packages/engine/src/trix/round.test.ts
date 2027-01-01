import { createDeck, type Seat } from '../core/cards';
import { type Hands } from '../core/deal';
import { c, dealWith, expectEngineError } from '../test-utils';
import { KING_OF_HEARTS, QUEENS } from './contracts';
import {
  applyTrixRound,
  contractsLeft,
  createTrixRound,
  fitsLayout,
  legalTrickCards,
  legalTrixRoundActions,
  seatsFromKing,
  type TrixAction,
  type TrixRoundState,
  trixRoundViewFor,
} from './round';
import {
  choose,
  COMPLEX,
  double,
  expectRefused,
  moves,
  must,
  NO_DOUBLING,
  ONE_SUIT_EACH,
  PASS,
  play,
  roundOf,
  SEATS,
  SOLO,
} from './test-helpers';

/** Every seat answers the doubling with no card. */
const noDoubles = [double(), double(), double(), double()];

/** Plays the round to its end by always taking the first legal move. */
function playOut(state: TrixRoundState): TrixRoundState {
  let round = state;
  for (let i = 0; i < 500 && round.phase !== 'ENDED'; i++) {
    const seat = round.turn ?? 0;
    const [action] = legalTrixRoundActions(round, seat);
    round = moves(round, must(action)).state;
  }
  return round;
}

describe('TRIX_RULES §3 — a new round', () => {
  it('opens with the king choosing', () => {
    const round = roundOf(ONE_SUIT_EACH, { king: 2 });
    expect(round).toMatchObject({ phase: 'CHOOSING', turn: 2, king: 2, contract: null });
    expect(contractsLeft(round)).toEqual(['KING', 'QUEENS', 'DIAMONDS', 'TRICKS', 'TRIX']);
    expect(seatsFromKing(round)).toEqual([2, 3, 0, 1]);
  });

  it('refuses bad seats, bad hands and a kingdom with no game left', () => {
    expectEngineError(() => createTrixRound(4 as Seat, 0, [], ONE_SUIT_EACH, SOLO), 'INVALID_SEAT');
    expectEngineError(
      () => createTrixRound(0, -1 as Seat, [], ONE_SUIT_EACH, SOLO),
      'INVALID_SEAT',
    );
    const short = [[1], [], [], []] as unknown as Hands;
    expectEngineError(() => createTrixRound(0, 0, [], short, SOLO), 'INVALID_DECK');
    expectEngineError(
      () => createTrixRound(0, 0, ['COMPLEX', 'TRIX'], ONE_SUIT_EACH, COMPLEX),
      'INVALID_ACTION',
    );
    expectEngineError(
      () => createTrixRound(0, 0, ['COMPLEX'], ONE_SUIT_EACH, SOLO),
      'INVALID_ACTION',
    );
  });

  it('§3.3 lets the king choose only a game left in the kingdom', () => {
    const round = roundOf(ONE_SUIT_EACH, { played: ['KING', 'TRIX'] });
    expect(legalTrixRoundActions(round, 0)).toEqual([
      choose('QUEENS'),
      choose('DIAMONDS'),
      choose('TRICKS'),
    ]);
    expectRefused(applyTrixRound(round, 0, choose('TRIX')), 'INVALID_ACTION');
    expectRefused(applyTrixRound(round, 0, choose('COMPLEX')), 'INVALID_ACTION');
    expectRefused(applyTrixRound(round, 1, choose('QUEENS')), 'NOT_YOUR_TURN');
    expectRefused(applyTrixRound(round, 0, play(0)), 'WRONG_PHASE');
    expect(legalTrixRoundActions(round, 1)).toEqual([]);
  });

  it('§7.1 offers Complex and Trix in a Complex kingdom', () => {
    const round = roundOf(ONE_SUIT_EACH, { config: COMPLEX });
    expect(legalTrixRoundActions(round, 0)).toEqual([choose('COMPLEX'), choose('TRIX')]);
  });

  it('refuses malformed moves and any seat that is not one', () => {
    const round = roundOf(ONE_SUIT_EACH);
    const bad = [
      { type: 'BID' },
      null,
      { type: 'CHOOSE_CONTRACT', contract: 'SANS' },
      { type: 'DOUBLE', cards: 'all' },
      { type: 'DOUBLE', cards: [1, 1] },
      { type: 'DOUBLE', cards: [60] },
      { type: 'DOUBLE', cards: [1, 2, 3, 4, 5, 6] },
      { type: 'PLAY_CARD', card: 52 },
    ];
    for (const action of bad) {
      expectRefused(applyTrixRound(round, 0, action as unknown as TrixAction), 'INVALID_ACTION');
    }
    expectRefused(applyTrixRound(round, 7 as Seat, choose('KING')), 'INVALID_SEAT');
    expect(legalTrixRoundActions(round, 7 as Seat)).toEqual([]);
    expect(() => trixRoundViewFor(round, 7 as Seat)).toThrow();
  });
});

describe('TRIX_RULES §6 — doubling', () => {
  const hands = dealWith(1, [
    KING_OF_HEARTS,
    ...QUEENS.slice(0, 2),
    ...[0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
  ]);

  it('asks every seat in order from the king, and makes each double public', () => {
    const round = roundOf(hands, { king: 3 });
    const step = moves(round, choose('KING'));
    expect(step.state).toMatchObject({ phase: 'DOUBLING', turn: 3, contract: 'KING' });
    expect(step.events).toEqual([
      { type: 'CONTRACT_CHOSEN', seat: 3, contract: 'KING' },
      { type: 'PHASE_CHANGED', phase: 'DOUBLING' },
      { type: 'TURN', seat: 3 },
    ]);
    const three = moves(step.state, double());
    expect(three.state.turn).toBe(0);
    const zero = moves(three.state, double());
    expect(legalTrixRoundActions(zero.state, 1)).toEqual([double(), double(KING_OF_HEARTS)]);
    expectRefused(applyTrixRound(zero.state, 1, double(QUEENS[0] ?? 0)), 'INVALID_ACTION');
    expectRefused(applyTrixRound(zero.state, 1, play(0)), 'WRONG_PHASE');
    expectRefused(applyTrixRound(zero.state, 2, double()), 'NOT_YOUR_TURN');
    expect(legalTrixRoundActions(zero.state, 2)).toEqual([]);
    const one = moves(zero.state, double(KING_OF_HEARTS));
    expect(one.state.doubles).toEqual([{ seat: 1, card: KING_OF_HEARTS }]);
    const done = moves(one.state, double());
    expect(done.state).toMatchObject({ phase: 'PLAYING', turn: 3, answered: [3, 0, 1, 2] });
    expect(done.events.at(-1)).toEqual({ type: 'TURN', seat: 3 });
  });

  it('lets a seat double any of the queens it holds, or the K♥ too in Complex', () => {
    const queens = moves(roundOf(hands, { king: 1 }), choose('QUEENS')).state;
    expect(legalTrixRoundActions(queens, 1)).toHaveLength(4);
    const complex = moves(roundOf(hands, { king: 1, config: COMPLEX }), choose('COMPLEX')).state;
    expect(legalTrixRoundActions(complex, 1)).toHaveLength(8);
    const sorted = moves(complex, double(QUEENS[1] ?? 0, KING_OF_HEARTS, QUEENS[0] ?? 0));
    expect(sorted.events[0]).toEqual({
      type: 'DOUBLED',
      seat: 1,
      cards: [QUEENS[0], QUEENS[1], KING_OF_HEARTS],
    });
  });

  it('skips doubling for the Diamonds, the Tricks and Trix, and when the room has none', () => {
    for (const game of ['DIAMONDS', 'TRICKS'] as const) {
      expect(moves(roundOf(hands), choose(game)).state.phase).toBe('PLAYING');
    }
    expect(moves(roundOf(hands), choose('TRIX')).state.phase).toBe('LAYOUT');
    expect(moves(roundOf(hands, { config: NO_DOUBLING }), choose('KING')).state.phase).toBe(
      'PLAYING',
    );
  });
});

describe('TRIX_RULES §5 — trick games', () => {
  it('§5.2 makes everyone follow suit; the highest of the led suit takes it, no trump', () => {
    const round = moves(roundOf(dealWith(0, createDeck().slice(0, 13))), choose('TRICKS')).state;
    const lead = round.hands[0][0] ?? 0;
    const step = moves(round, play(lead));
    expect(step.events).toEqual([
      { type: 'CARD_PLAYED', seat: 0, card: lead },
      { type: 'TURN', seat: 1 },
    ]);
    expectRefused(applyTrixRound(step.state, 0, play(1)), 'NOT_YOUR_TURN');
    expectRefused(applyTrixRound(step.state, 1, play(0)), 'CARD_NOT_IN_HAND');
    expectRefused(applyTrixRound(step.state, 1, double()), 'WRONG_PHASE');
  });

  it('§5.3 keeps hearts from being led in the King while another suit is in hand', () => {
    const hand = [c('hearts', 2), c('hearts', 3), c('clubs', 9)];
    expect(legalTrickCards(hand, [], 'KING')).toEqual([c('clubs', 9)]);
    expect(legalTrickCards(hand, [], 'COMPLEX')).toEqual([c('clubs', 9)]);
    expect(legalTrickCards(hand, [], 'QUEENS')).toEqual(hand);
    expect(legalTrickCards([c('hearts', 2)], [], 'KING')).toEqual([c('hearts', 2)]);
  });

  it('§5.3 makes a player with no card of the led suit give up the K♥', () => {
    const hand = [KING_OF_HEARTS, c('spades', 9), c('diamonds', 4)];
    const trick = [{ seat: 1 as Seat, card: c('clubs', 5) }];
    expect(legalTrickCards(hand, trick, 'KING')).toEqual([KING_OF_HEARTS]);
    expect(legalTrickCards([...hand, c('clubs', 2)], trick, 'KING')).toEqual([c('clubs', 2)]);
    expect(legalTrickCards(hand, trick, 'TRICKS')).toEqual(hand);
  });

  it('§5.4 ends the King as soon as the K♥ is taken', () => {
    const round = moves(roundOf(ONE_SUIT_EACH, { config: NO_DOUBLING }), choose('KING')).state;
    // Seat 0 holds only clubs: it leads them; seat 2 (only hearts) is void and must give the K♥.
    const step = moves(round, play(c('clubs', 2)), play(c('diamonds', 2)), play(KING_OF_HEARTS));
    const ended = moves(step.state, play(c('spades', 2)));
    expect(ended.state).toMatchObject({ phase: 'ENDED', turn: null });
    expect(ended.state.completedTricks).toHaveLength(1);
    expect(ended.events.slice(-3)).toEqual([
      { type: 'TRICK_WON', seat: 0, trick: 1, plays: ended.state.completedTricks[0]?.plays },
      { type: 'ROUND_ENDED' },
      { type: 'PHASE_CHANGED', phase: 'ENDED' },
    ]);
    expectRefused(applyTrixRound(ended.state, 0, play(c('clubs', 3))), 'WRONG_PHASE');
    expect(legalTrixRoundActions(ended.state, 0)).toEqual([]);
  });

  it('§5.4 ends the Queens at the fourth queen, the Diamonds at the last diamond', () => {
    const queens = playOut(moves(roundOf(ONE_SUIT_EACH), choose('QUEENS'), ...noDoubles).state);
    const taken = queens.completedTricks.flatMap((t) => t.plays.map((p) => p.card));
    expect(QUEENS.every((queen) => taken.includes(queen))).toBe(true);
    expect(queens.completedTricks.length).toBeLessThan(13);

    const diamonds = playOut(moves(roundOf(ONE_SUIT_EACH), choose('DIAMONDS')).state);
    expect(diamonds.completedTricks).toHaveLength(13);
    const tricks = playOut(moves(roundOf(ONE_SUIT_EACH), choose('TRICKS')).state);
    expect(tricks.completedTricks).toHaveLength(13);
    expect(tricks.tricksWon).toEqual([13, 0, 0, 0]);
  });

  it('§7 plays Complex until every trick is played', () => {
    const complex = moves(roundOf(ONE_SUIT_EACH, { config: COMPLEX }), choose('COMPLEX'));
    const ended = playOut(moves(complex.state, ...noDoubles).state);
    expect(ended.completedTricks).toHaveLength(13);
  });
});

describe('TRIX_RULES §8 — Trix', () => {
  it('builds rows from the Jacks; the first out scores best and the last takes fourth', () => {
    let round = moves(roundOf(ONE_SUIT_EACH), choose('TRIX')).state;
    expect(round).toMatchObject({ phase: 'LAYOUT', turn: 0 });
    expect(legalTrixRoundActions(round, 0)).toEqual([play(c('clubs', 11))]);
    expectRefused(applyTrixRound(round, 0, play(c('clubs', 10))), 'INVALID_ACTION');
    expectRefused(applyTrixRound(round, 0, play(c('hearts', 11))), 'CARD_NOT_IN_HAND');
    expectRefused(applyTrixRound(round, 0, PASS), 'INVALID_ACTION');
    expectRefused(applyTrixRound(round, 0, double()), 'WRONG_PHASE');
    expectRefused(applyTrixRound(round, 1, PASS), 'NOT_YOUR_TURN');
    round = moves(round, play(c('clubs', 11))).state;
    expect(round.rows[0]).toEqual({ low: 11, high: 11 });
    expect(fitsLayout(round.rows, c('clubs', 10))).toBe(true);
    expect(fitsLayout(round.rows, c('clubs', 12))).toBe(true);
    expect(fitsLayout(round.rows, c('clubs', 9))).toBe(false);
    const ended = playOut(round);
    expect(ended.finished).toEqual([0, 1, 2, 3]);
    expect(ended.layoutPlays).toHaveLength(52 - ended.hands[3].length);
    expect(ended.hands[3].length).toBeGreaterThan(0);
    expect(ended.phase).toBe('ENDED');
  });

  it('§8.2 lets a player pass only with no card that fits', () => {
    const jacks = [c('clubs', 11), c('diamonds', 11), c('hearts', 11), c('spades', 11)];
    const hands = dealWith(0, [
      ...jacks,
      ...[2, 3, 4, 5, 6, 7, 8, 9, 10].map((r) => c('clubs', r)),
    ]);
    let round = moves(roundOf(hands), choose('TRIX')).state;
    round = moves(round, play(c('diamonds', 11))).state;
    const seat = round.turn ?? 0;
    const legal = legalTrixRoundActions(round, seat);
    if (legal.some((a) => a.type === 'PASS')) {
      expect(legal).toEqual([PASS]);
      const passed = moves(round, PASS);
      expect(passed.events).toEqual([
        { type: 'PASSED', seat },
        { type: 'TURN', seat: passed.state.turn },
      ]);
    } else {
      expectRefused(applyTrixRound(round, seat, PASS), 'INVALID_ACTION');
    }
    const ended = playOut(round);
    expect([...ended.finished].sort()).toEqual([...SEATS]);
    expect(new Set(ended.finished).size).toBe(4);
  });
});

describe('the seat view', () => {
  it('holds the viewer’s own hand and the public round, nothing else', () => {
    const round = moves(roundOf(ONE_SUIT_EACH), choose('KING'), double()).state;
    for (const seat of SEATS) {
      const view = trixRoundViewFor(round, seat);
      expect(view.hand).toEqual(round.hands.at(seat));
      expect(view).not.toHaveProperty('hands');
      expect(view).toMatchObject({ seat, king: 0, contract: 'KING', answered: [0] });
    }
  });
});
