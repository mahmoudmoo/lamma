import { assert, boolean, constantFrom, integer, property, record } from 'fast-check';

import { createDeck, type Seat, type Trump } from '../core/cards';
import { deal, type Hands } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { seatValue } from '../core/seats';
import { shuffle } from '../core/shuffle';
import { ESTIMATION_PUBLIC_LISTS, numberListsIn } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { beats, TRUMPS } from './bidding';
import { DEFAULT_RULE_CONFIG, resolveRuleConfig, type RuleConfig } from './config';
import {
  apply,
  type ApplyResult,
  createRound,
  legalActions,
  type RoundAction,
  type RoundState,
  type SeatView,
  viewFor,
} from './round';

const PASS: RoundAction = { type: 'PASS' };
const DASH: RoundAction = { type: 'DASH_CALL' };
const NO_DASH: RoundAction = { type: 'NO_DASH_CALL' };
const call = (tricks: number, trump: Trump): RoundAction => ({ type: 'CALL', tricks, trump });
const est = (tricks: number): RoundAction => ({ type: 'ESTIMATE', tricks });

const HANDS: Hands = deal(createDeck(), 0);

/** A fresh round, still at the Dash Call question (§3.3) when the room allows Dash Calls. */
function askedRound(dealer: Seat = 0, config: RuleConfig = DEFAULT_RULE_CONFIG): RoundState {
  return createRound(dealer, HANDS, config);
}

/** A round in the call phase: `dashers` said yes to the Dash Call question, everyone else no. */
function newRound(
  dealer: Seat = 0,
  config: RuleConfig = DEFAULT_RULE_CONFIG,
  dashers: readonly Seat[] = [],
): RoundState {
  let state = askedRound(dealer, config);
  while (state.phase === 'DASH_CALLING' && state.turn !== null) {
    const seat = state.turn;
    state = ok(apply(state, seat, dashers.includes(seat) ? DASH : NO_DASH)).state;
  }
  return state;
}

function ok(result: ApplyResult | EngineError): ApplyResult {
  if (result instanceof EngineError)
    throw new Error(`Unexpected ${result.code}: ${result.message}`);
  return result;
}

/** Plays a scripted sequence of `[seat, action]` moves that must all be legal. */
function play(state: RoundState, moves: readonly (readonly [Seat, RoundAction])[]): ApplyResult {
  let result: ApplyResult = { state, events: [] };
  for (const [seat, action] of moves) result = ok(apply(result.state, seat, action));
  return result;
}

function expectError(result: ApplyResult | EngineError, code: EngineErrorCode): void {
  expect(result).toBeInstanceOf(EngineError);
  expect((result as EngineError).code).toBe(code);
}

describe('GAME_RULES §1 / §3.2 — call order', () => {
  it('orders trumps Sans > ♠ > ♥ > ♦ > ♣', () => {
    expect(TRUMPS).toEqual(['clubs', 'diamonds', 'hearts', 'spades', 'sans']);
  });

  it('beats a call with more tricks, or the same tricks and a higher trump', () => {
    expect(beats({ tricks: 4, trump: 'clubs' }, null)).toBe(true);
    expect(beats({ tricks: 6, trump: 'clubs' }, { tricks: 5, trump: 'sans' })).toBe(true);
    expect(beats({ tricks: 5, trump: 'sans' }, { tricks: 5, trump: 'spades' })).toBe(true);
    expect(beats({ tricks: 5, trump: 'spades' }, { tricks: 5, trump: 'hearts' })).toBe(true);
    expect(beats({ tricks: 5, trump: 'hearts' }, { tricks: 5, trump: 'hearts' })).toBe(false);
    expect(beats({ tricks: 5, trump: 'clubs' }, { tricks: 5, trump: 'diamonds' })).toBe(false);
    expect(beats({ tricks: 4, trump: 'sans' }, { tricks: 5, trump: 'clubs' })).toBe(false);
  });
});

describe('GAME_RULES §3.1 — turn order, minimum and maximum call', () => {
  it('starts with the player after the dealer and moves clockwise', () => {
    expect(newRound(0).turn).toBe(1);
    expect(newRound(3).turn).toBe(0);
    const { state, events } = play(newRound(3), [[0, PASS]]);
    expect(state.turn).toBe(1);
    expect(events).toEqual([
      { type: 'PASSED', seat: 0 },
      { type: 'TURN', seat: 1 },
    ]);
  });

  it('rejects a move out of turn', () => {
    expectError(apply(newRound(0), 2, PASS), 'NOT_YOUR_TURN');
    expectError(apply(newRound(0), 0, call(5, 'spades')), 'NOT_YOUR_TURN');
  });

  it('accepts calls from the minimum (4) to 13', () => {
    expect(play(newRound(), [[1, call(4, 'clubs')]]).state.highestCall).toEqual({
      seat: 1,
      tricks: 4,
      trump: 'clubs',
    });
    expect(play(newRound(), [[1, call(13, 'sans')]]).state.highestCall?.tricks).toBe(13);
  });

  it('rejects a call below the minimum', () => {
    expectError(apply(newRound(), 1, call(3, 'sans')), 'CALL_TOO_LOW');
    expectError(apply(newRound(), 1, call(0, 'sans')), 'CALL_TOO_LOW');
    const strict = resolveRuleConfig({ minCall: 5 });
    expectError(apply(newRound(0, strict), 1, call(4, 'sans')), 'CALL_TOO_LOW');
  });

  it('rejects a call above 13 or with an unknown trump as malformed', () => {
    expectError(apply(newRound(), 1, call(14, 'clubs')), 'INVALID_ACTION');
    expectError(apply(newRound(), 1, call(5.5, 'clubs')), 'INVALID_ACTION');
    expectError(apply(newRound(), 1, call(5, 'stars' as Trump)), 'INVALID_ACTION');
  });
});

describe('GAME_RULES §3.2 — beating the current call', () => {
  const opened = (): RoundState => play(newRound(), [[1, call(5, 'hearts')]]).state;

  it('accepts a higher trump at the same number, or a higher number', () => {
    expect(ok(apply(opened(), 2, call(5, 'spades'))).state.highestCall?.seat).toBe(2);
    expect(ok(apply(opened(), 2, call(5, 'sans'))).state.highestCall?.trump).toBe('sans');
    expect(ok(apply(opened(), 2, call(6, 'clubs'))).state.highestCall?.tricks).toBe(6);
  });

  it('rejects an equal or lower call', () => {
    expectError(apply(opened(), 2, call(5, 'hearts')), 'CALL_NOT_HIGHER');
    expectError(apply(opened(), 2, call(5, 'diamonds')), 'CALL_NOT_HIGHER');
    expectError(apply(opened(), 2, call(4, 'sans')), 'CALL_NOT_HIGHER');
  });
});

describe('GAME_RULES §3.3 — Dash Call, asked first on its own', () => {
  it('asks each seat in turn from the player after the dealer, before the call phase', () => {
    const asked = askedRound(0);
    expect(asked).toMatchObject({ phase: 'DASH_CALLING', turn: 1 });
    expect(legalActions(asked, 1)).toEqual([DASH, NO_DASH]);
    expectError(apply(asked, 1, call(5, 'clubs')), 'WRONG_PHASE');
    expectError(apply(asked, 1, PASS), 'WRONG_PHASE');
    expectError(apply(asked, 2, NO_DASH), 'NOT_YOUR_TURN');
    const { state, events } = play(asked, [
      [1, NO_DASH],
      [2, DASH],
      [3, NO_DASH],
      [0, NO_DASH],
    ]);
    expect(seatValue(state.seats, 2).dashCall).toBe(true);
    expect(state).toMatchObject({ phase: 'CALLING', turn: 1 });
    expect(events).toEqual([
      { type: 'NO_DASH_CALL', seat: 0 },
      { type: 'PHASE_CHANGED', phase: 'CALLING' },
      { type: 'TURN', seat: 1 },
    ]);
  });

  it('announces a Dash Call and hands the question to the next seat', () => {
    const { state, events } = play(askedRound(0), [[1, DASH]]);
    expect(state.phase).toBe('DASH_CALLING');
    expect(events).toEqual([
      { type: 'DASH_CALLED', seat: 1 },
      { type: 'TURN', seat: 2 },
    ]);
  });

  it('skips a Dash Caller for the rest of the call phase', () => {
    const state = play(newRound(0, DEFAULT_RULE_CONFIG, [1]), [
      [2, call(5, 'clubs')],
      [3, call(6, 'clubs')],
      [0, PASS],
    ]).state;
    expect(state.turn).toBe(2); // seat 1 is skipped
    expectError(apply(state, 1, call(7, 'clubs')), 'ALREADY_PASSED');
  });

  it('starts the call phase with the first seat after the dealer that did not Dash Call', () => {
    expect(newRound(0, DEFAULT_RULE_CONFIG, [1]).turn).toBe(2);
  });

  it('offers no Dash Call in the call phase', () => {
    const state = newRound();
    expect(legalActions(state, 1)).not.toContainEqual(DASH);
    expectError(apply(state, 1, DASH), 'WRONG_PHASE');
    expectError(apply(state, 1, NO_DASH), 'WRONG_PHASE');
  });

  it('ends the question as soon as 2 seats Dash Called, so nobody is asked in vain', () => {
    const { state, events } = play(askedRound(0), [
      [1, DASH],
      [2, DASH],
    ]);
    expect(state).toMatchObject({ phase: 'CALLING', turn: 3 });
    expect(events.slice(1)).toEqual([
      { type: 'PHASE_CHANGED', phase: 'CALLING' },
      { type: 'TURN', seat: 3 },
    ]);
  });

  it('refuses a third Dash Call under a 2-limit and lists only "no" then', () => {
    const config = resolveRuleConfig({ maxDashCallsPerRound: 3 });
    const two = play(askedRound(0, config), [
      [1, DASH],
      [2, DASH],
    ]).state;
    expect(legalActions(two, 3)).toEqual([DASH, NO_DASH]);
    const limited = { ...two, config: { ...two.config, maxDashCallsPerRound: 2 } };
    expectError(apply(limited, 3, DASH), 'DASH_CALL_LIMIT');
    expect(legalActions(limited, 3)).toEqual([NO_DASH]);
  });

  it('goes straight to the call phase when the room turned Dash Calls off', () => {
    const config = resolveRuleConfig({ dashCallEnabled: false });
    const state = askedRound(0, config);
    expect(state).toMatchObject({ phase: 'CALLING', turn: 1 });
    expectError(apply(state, 1, DASH), 'WRONG_PHASE');
  });

  it('fixes a Dash Caller’s estimate at 0 and leaves them out of the estimation order', () => {
    const { state } = play(newRound(0, DEFAULT_RULE_CONFIG, [1]), [
      [2, call(5, 'spades')],
      [3, PASS],
      [0, PASS],
    ]);
    expect(seatValue(state.seats, 1).estimate).toBe(0);
    expect(state.estimationOrder).toEqual([3, 0]);
  });
});

describe('GAME_RULES §3.4 — passing is final; the call phase ends when the others are out', () => {
  it('rejects any move from a seat that passed', () => {
    const state = play(newRound(), [[1, PASS]]).state;
    expectError(apply(state, 1, call(5, 'clubs')), 'ALREADY_PASSED');
    expectError(apply(state, 1, PASS), 'ALREADY_PASSED');
  });

  it('plays a competitive call phase until three players are out after the last call', () => {
    const { state, events } = play(newRound(0), [
      [1, call(4, 'hearts')],
      [2, call(4, 'spades')],
      [3, PASS],
      [0, call(5, 'clubs')],
      [1, call(5, 'diamonds')],
      [2, PASS],
      [0, call(6, 'sans')],
      [1, PASS],
    ]);
    expect(state.phase).toBe('ESTIMATING');
    expect(state.caller).toBe(0);
    expect(state.contract).toEqual({ tricks: 6, trump: 'sans' });
    expect(events).toEqual([
      { type: 'PASSED', seat: 1 },
      { type: 'CALLER_DECIDED', seat: 0, tricks: 6, trump: 'sans' },
      { type: 'PHASE_CHANGED', phase: 'ESTIMATING' },
      { type: 'TURN', seat: 1 },
    ]);
  });

  it('lets the highest caller win when the others pass straight away', () => {
    const { state } = play(newRound(2), [
      [3, call(7, 'hearts')],
      [0, PASS],
      [1, PASS],
      [2, PASS],
    ]);
    expect(state.caller).toBe(3);
    expect(seatValue(state.seats, 3).lastCall).toEqual({ tricks: 7, trump: 'hearts' });
  });
});

describe('GAME_RULES §3.5 — the Caller and the trump', () => {
  it('makes the highest caller the Caller, their trump the trump, and their call their estimate', () => {
    const { state } = play(newRound(), [
      [1, PASS],
      [2, call(5, 'diamonds')],
      [3, PASS],
      [0, PASS],
    ]);
    expect(state.caller).toBe(2);
    expect(state.contract?.trump).toBe('diamonds');
    expect(seatValue(state.seats, 2).estimate).toBe(5);
    expect(state.estimationOrder).toEqual([3, 0, 1]);
    expect(state.turn).toBe(3);
  });
});

describe('GAME_RULES §3.6 — nobody calls', () => {
  it('ends in REDEAL by the next dealer when all four pass', () => {
    const { state, events } = play(newRound(1), [
      [2, PASS],
      [3, PASS],
      [0, PASS],
      [1, PASS],
    ]);
    expect(state.phase).toBe('REDEAL');
    expect(state.turn).toBeNull();
    expect(events).toEqual([
      { type: 'PASSED', seat: 1 },
      { type: 'REDEAL', nextDealer: 2 },
      { type: 'PHASE_CHANGED', phase: 'REDEAL' },
    ]);
    expectError(apply(state, 2, call(5, 'clubs')), 'WRONG_PHASE');
    expect(legalActions(state, 2)).toEqual([]);
  });

  it('also redeals when the only non-passes are Dash Calls', () => {
    const { state } = play(newRound(0, DEFAULT_RULE_CONFIG, [1, 3]), [
      [2, PASS],
      [0, PASS],
    ]);
    expect(state.phase).toBe('REDEAL');
  });

  it('forces the dealer to call under the "dealerMustCall" house rule', () => {
    const config = resolveRuleConfig({ allPass: 'dealerMustCall' });
    const state = play(newRound(0, config), [
      [1, PASS],
      [2, PASS],
      [3, PASS],
    ]).state;
    expectError(apply(state, 0, PASS), 'MUST_CALL');
    expect(legalActions(state, 0).every((action) => action.type === 'CALL')).toBe(true);
    expect(ok(apply(state, 0, call(4, 'clubs'))).state.caller).toBe(0);
  });

  it('forces the last seat still in to call when the dealer Dash Called ("dealerMustCall")', () => {
    const config = resolveRuleConfig({ allPass: 'dealerMustCall' });
    const state = play(newRound(0, config, [0]), [
      [1, PASS],
      [2, PASS],
    ]).state;
    expect(state.turn).toBe(3);
    expectError(apply(state, 3, PASS), 'MUST_CALL');
    expect(ok(apply(state, 3, call(4, 'clubs'))).state.caller).toBe(3);
  });
});

describe('GAME_RULES §4.1 — estimates from 0 to the Caller’s number, in order', () => {
  const estimating = (): RoundState =>
    play(newRound(), [
      [1, call(5, 'hearts')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
    ]).state;

  it('asks the players after the Caller in clockwise order', () => {
    const state = estimating();
    expect(state.estimationOrder).toEqual([2, 3, 0]);
    expectError(apply(state, 3, est(2)), 'NOT_YOUR_TURN');
    expectError(apply(state, 1, est(2)), 'NOT_YOUR_TURN'); // the Caller does not estimate
    const after = play(state, [
      [2, est(2)],
      [3, est(3)],
    ]).state;
    expect(after.turn).toBe(0);
  });

  it('accepts 0 … call and rejects anything outside', () => {
    expect(seatValue(ok(apply(estimating(), 2, est(0))).state.seats, 2).estimate).toBe(0);
    expect(seatValue(ok(apply(estimating(), 2, est(5))).state.seats, 2).estimate).toBe(5);
    expectError(apply(estimating(), 2, est(6)), 'ESTIMATE_OUT_OF_RANGE');
    expectError(apply(estimating(), 2, est(-1)), 'ESTIMATE_OUT_OF_RANGE');
    expectError(apply(estimating(), 2, est(1.5)), 'INVALID_ACTION');
  });

  it('rejects estimates during the call phase and calls during estimation', () => {
    expectError(apply(newRound(), 1, est(3)), 'WRONG_PHASE');
    expectError(apply(estimating(), 2, PASS), 'WRONG_PHASE');
    expectError(apply(estimating(), 2, call(6, 'clubs')), 'WRONG_PHASE');
  });
});

describe('GAME_RULES §4.2–§4.3 — With and Dash', () => {
  it('flags an estimate equal to the call as With and 0 as Dash', () => {
    const state = play(newRound(), [
      [1, call(6, 'spades')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
    ]).state;
    const withMove = ok(apply(state, 2, est(6)));
    expect(withMove.events[0]).toEqual({
      type: 'ESTIMATED',
      seat: 2,
      tricks: 6,
      with: true,
      dash: false,
    });
    const dashMove = ok(apply(withMove.state, 3, est(0)));
    expect(dashMove.events[0]).toEqual({
      type: 'ESTIMATED',
      seat: 3,
      tricks: 0,
      with: false,
      dash: true,
    });
    const plain = ok(apply(dashMove.state, 0, est(2)));
    expect(plain.events[0]).toEqual({
      type: 'ESTIMATED',
      seat: 0,
      tricks: 2,
      with: false,
      dash: false,
    });
  });
});

describe('GAME_RULES §4.4 — risk rule', () => {
  const lastToEstimate = (): RoundState =>
    play(newRound(), [
      [1, call(5, 'clubs')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
      [2, est(3)],
      [3, est(4)],
    ]).state;

  it('refuses the number that makes the total 13 for the last estimator only', () => {
    const state = lastToEstimate();
    expectError(apply(state, 0, est(1)), 'RISK_TOTAL_13'); // 5 + 3 + 4 + 1 = 13
    expect(legalActions(state, 0)).toEqual([0, 2, 3, 4, 5].map(est));
    expect(ok(apply(state, 0, est(0))).state.totalEstimate).toBe(12);
  });

  it('does not restrict earlier estimators even if the running total reaches 13', () => {
    const state = play(newRound(), [
      [1, call(7, 'clubs')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
    ]).state;
    expect(seatValue(ok(apply(state, 2, est(6))).state.seats, 2).estimate).toBe(6); // 7 + 6 = 13, not last
  });

  it('applies to the last estimator when Dash Callers are skipped', () => {
    const state = play(newRound(0, DEFAULT_RULE_CONFIG, [1]), [
      [2, call(6, 'hearts')],
      [3, PASS],
      [0, PASS],
      [3, est(4)],
    ]).state;
    expect(state.turn).toBe(0);
    expectError(apply(state, 0, est(3)), 'RISK_TOTAL_13'); // 0 + 6 + 4 + 3 = 13
  });

  it('lets the last estimator make 13 when the room turned the rule off', () => {
    const state = play(newRound(0, resolveRuleConfig({ riskRule: false })), [
      [1, call(5, 'clubs')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
      [2, est(3)],
      [3, est(4)],
    ]).state;
    expect(legalActions(state, 0)).toEqual([0, 1, 2, 3, 4, 5].map(est));
    expect(ok(apply(state, 0, est(1))).state.totalEstimate).toBe(13);
  });
});

describe('GAME_RULES §4.5 — Over / Under, then play', () => {
  it('marks a total above 13 as Over and hands the lead to the Caller', () => {
    const { state, events } = play(newRound(), [
      [1, call(6, 'spades')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
      [2, est(4)],
      [3, est(2)],
      [0, est(3)],
    ]);
    expect(state).toMatchObject({ phase: 'PLAYING', turn: 1, totalEstimate: 15, balance: 'over' });
    expect(events.slice(1)).toEqual([
      { type: 'ESTIMATION_DONE', total: 15, balance: 'over' },
      { type: 'PHASE_CHANGED', phase: 'PLAYING' },
      { type: 'TURN', seat: 1 },
    ]);
    expectError(apply(state, 1, est(3)), 'WRONG_PHASE');
    // §5.1 — the Caller leads, with any card.
    expect(legalActions(state, 1)).toHaveLength(13);
    expect(legalActions(state, 2)).toEqual([]);
  });

  it('marks a total below 13 as Under', () => {
    const { state } = play(newRound(), [
      [1, call(4, 'clubs')],
      [2, PASS],
      [3, PASS],
      [0, PASS],
      [2, est(1)],
      [3, est(2)],
      [0, est(3)],
    ]);
    expect(state.balance).toBe('under');
    expect(state.totalEstimate).toBe(10);
  });

  it('skips estimation when everyone else Dash Called (only possible with a 3-Dash-Call house rule)', () => {
    const config = resolveRuleConfig({ maxDashCallsPerRound: 3 });
    const { state } = play(newRound(0, config, [1, 2, 3]), [[0, call(13, 'sans')]]);
    expect(state).toMatchObject({ phase: 'PLAYING', turn: 0, totalEstimate: 13, balance: 'exact' });
    expect(state.estimationOrder).toEqual([]);
  });
});

describe('round construction and immutability', () => {
  it('rejects an invalid dealer or hands', () => {
    expect(() => createRound(4 as Seat, HANDS)).toThrow(EngineError);
    expect(() => createRound(0, [HANDS[0], HANDS[1], HANDS[2]] as unknown as Hands)).toThrow(
      EngineError,
    );
    const duplicated: Hands = [HANDS[0], HANDS[0], HANDS[2], HANDS[3]];
    expect(() => createRound(0, duplicated)).toThrow(EngineError);
  });

  it('rejects an invalid seat or unknown action', () => {
    expectError(apply(newRound(), 5 as Seat, PASS), 'INVALID_SEAT');
    expectError(apply(newRound(), 1, { type: 'PLAY' } as unknown as RoundAction), 'INVALID_ACTION');
    expectError(apply(newRound(), 1, null as unknown as RoundAction), 'INVALID_ACTION');
    expect(legalActions(newRound(), 7 as Seat)).toEqual([]);
    expect(() => seatValue(newRound().seats, 4 as Seat)).toThrow(EngineError);
  });

  it('never mutates the previous state and returns frozen states', () => {
    const before = newRound();
    const snapshot = JSON.stringify(before);
    const after = ok(apply(before, 1, call(5, 'clubs'))).state;
    expect(JSON.stringify(before)).toBe(snapshot);
    expect(after).not.toBe(before);
    expect(Object.isFrozen(after)).toBe(true);
    expect(Object.isFrozen(seatValue(after.seats, 1))).toBe(true);
    expect(Object.isFrozen(seatValue(after.hands, 0))).toBe(true);
  });

  it('leaves the state untouched when a move is rejected', () => {
    const before = newRound();
    const snapshot = JSON.stringify(before);
    expectError(apply(before, 1, call(2, 'clubs')), 'CALL_TOO_LOW');
    expect(JSON.stringify(before)).toBe(snapshot);
  });
});

/** Every action shape a client could send, legal or not, including out-of-range numbers. */
const ACTION_UNIVERSE: readonly RoundAction[] = [
  PASS,
  DASH,
  NO_DASH,
  ...Array.from({ length: 16 }, (_, tricks) =>
    TRUMPS.map((trump) => call(tricks - 1, trump)),
  ).flat(),
  ...Array.from({ length: 16 }, (_, tricks) => est(tricks - 1)),
  ...Array.from({ length: 54 }, (_, card): RoundAction => ({ type: 'PLAY_CARD', card: card - 1 })),
];

const SEATS: Seat[] = [0, 1, 2, 3];

const configArbitrary = record({
  minCall: integer({ min: 1, max: 7 }),
  dashCallEnabled: boolean(),
  maxDashCallsPerRound: integer({ min: 0, max: 3 }),
  allPass: constantFrom<'redeal' | 'dealerMustCall'>('redeal', 'dealerMustCall'),
});

/** Plays a random legal game from a random deal, calling `check` on every state reached. */
function randomRound(
  seed: number,
  overrides: Partial<RuleConfig>,
  check: (state: RoundState) => void,
): RoundState {
  const rng = new SeededRng(seed);
  const dealer = rng.randomInt(4) as Seat;
  let state = createRound(
    dealer,
    deal(shuffle(createDeck(), rng), dealer),
    resolveRuleConfig(overrides),
  );
  check(state);
  for (
    let step = 0;
    step < 400 && ['DASH_CALLING', 'CALLING', 'ESTIMATING', 'PLAYING'].includes(state.phase);
    step++
  ) {
    const turn = state.turn;
    if (turn === null) throw new Error('A live phase always has a seat to move');
    const options = legalActions(state, turn);
    // Bias towards the first option (pass / lowest) so call phases end; otherwise pick uniformly.
    const choice = options.at(rng.randomInt(2) === 0 ? 0 : rng.randomInt(options.length));
    if (choice === undefined) throw new Error('The seat to move always has a legal action');
    state = ok(apply(state, turn, choice)).state;
    check(state);
  }
  return state;
}

describe('legalActions ⇔ apply (property)', () => {
  it('lists exactly the actions apply accepts, for every seat at every step', () => {
    assert(
      property(integer({ min: 0, max: 2 ** 31 - 1 }), configArbitrary, (seed, overrides) => {
        const final = randomRound(seed, overrides, (state) => {
          for (const seat of SEATS) {
            const legal = legalActions(state, seat);
            for (const action of ACTION_UNIVERSE) {
              const accepted = !(apply(state, seat, action) instanceof EngineError);
              expect(accepted).toBe(
                legal.some((candidate) => JSON.stringify(candidate) === JSON.stringify(action)),
              );
            }
            // Only the seat whose turn it is can move, and it always has a move.
            const canMove =
              ['DASH_CALLING', 'CALLING', 'ESTIMATING', 'PLAYING'].includes(state.phase) &&
              state.turn === seat;
            expect(legal.length > 0).toBe(canMove);
          }
        });
        expect(['ENDED', 'REDEAL']).toContain(final.phase);
        if (final.phase === 'ENDED') {
          // §4.4 — the risk rule holds whenever anyone estimated.
          if (final.estimationOrder.length > 0) expect(final.totalEstimate).not.toBe(13);
          // §5.1 — the Caller led the first trick.
          expect(final.completedTricks[0]?.plays[0]?.seat).toBe(final.caller);
        }
      }),
      { numRuns: 60 },
    );
  });
});

const VIEW_KEYS = [
  'balance',
  'caller',
  'completedTricks',
  'config',
  'contract',
  'currentTrick',
  'dealer',
  'estimationOrder',
  'hand',
  'handSizes',
  'highestCall',
  'phase',
  'seat',
  'seats',
  'totalEstimate',
  'tricksWon',
  'turn',
];

describe('Engineering Standards §10 — viewFor never contains other hands', () => {
  it('has no `hands` field at the type level', () => {
    type LeaksHands = 'hands' extends keyof SeatView ? true : false;
    const leaks: LeaksHands = false;
    expect(leaks).toBe(false);
  });

  it('rejects an invalid seat', () => {
    expect(() => viewFor(newRound(), 4 as Seat)).toThrow(EngineError);
  });

  it('contains only the viewer’s hand and public fields at every step (property)', () => {
    assert(
      property(integer({ min: 0, max: 2 ** 31 - 1 }), configArbitrary, (seed, overrides) => {
        randomRound(seed, overrides, (state) => {
          for (const seat of SEATS) {
            const view = viewFor(state, seat);
            expect(Object.keys(view).sort()).toEqual(VIEW_KEYS);
            expect(view.hand).toEqual(seatValue(state.hands, seat));
            // Cards in a view: the viewer's hand plus cards already played (public, §5).
            const visibleCards = [
              ...view.hand,
              ...view.currentTrick.map((play) => play.card),
              ...view.completedTricks.flatMap((trick) => trick.plays.map((play) => play.card)),
            ];
            // Every other list of numbers might be cards, but for the known lists of seats and counts;
            // those must be the round's own public ones, so they can't carry cards either.
            const listed = numberListsIn(view, ESTIMATION_PUBLIC_LISTS).flat();
            const { estimationOrder, handSizes, tricksWon } = state;
            expect(view).toMatchObject({ estimationOrder, handSizes, tricksWon });
            for (const other of SEATS.filter((s) => s !== seat)) {
              const hidden: readonly number[] = seatValue(state.hands, other);
              for (const card of hidden) expect(visibleCards).not.toContain(card);
              expect(listed.filter((card) => hidden.includes(card))).toEqual([]);
            }
          }
        });
      }),
      {
        numRuns: 40,
        // A hand of cards 1 and 3 next to an `estimationOrder` of seats 1 and 3: not a leak. Failed
        // once in CI (seed -311234171, path "33:35:35").
        examples: [
          [
            1115926272,
            { minCall: 3, dashCallEnabled: true, maxDashCallsPerRound: 1, allPass: 'redeal' },
          ],
        ],
      },
    );
  });
});
