import { type Seat, type Trump } from '../core/cards';
import { EngineError } from '../core/errors';
import { type PerSeat } from '../core/seats';
import { expectEngineError, scriptTricks } from '../test-utils';
import { skipDashQuestion } from './bots/bot-test-helpers';
import { DEFAULT_RULE_CONFIG, resolveRuleConfig, type RuleConfig } from './config';
import {
  apply,
  type ApplyResult,
  createRound,
  type RoundAction,
  type RoundState,
  type Balance,
} from './round';
import {
  roundResult,
  type RoundResult,
  type ScoreRowKind,
  scoreRound,
  type SeatResult,
  type SeatScore,
} from './scoring';

/** Shorthand for a seat's result: estimate, tricks taken, Dash Call. */
const r = (estimate: number, tricks: number, dashCall = false): SeatResult => ({
  estimate,
  tricks,
  dashCall,
});

function result(
  seats: PerSeat<SeatResult>,
  balance: Balance = 'under',
  caller: Seat = 1,
): RoundResult {
  return { caller, balance, seats };
}

const rowsOf = (score: SeatScore): [ScoreRowKind, number][] =>
  score.rows.map((row) => [row.kind, row.points]);

const totals = (scores: PerSeat<SeatScore>): number[] => scores.map((s) => s.total);

describe('GAME_RULES §6 — one test per scoring row', () => {
  it('made it exactly: + (10 + e)', () => {
    const [s0] = scoreRound(result([r(3, 3), r(5, 5), r(2, 3), r(2, 2)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(s0)).toEqual([['exact', 13]]);
    expect(s0).toMatchObject({ role: 'estimator', made: true, total: 13 });
  });

  it('missed: − |t − e|', () => {
    const scores = scoreRound(result([r(3, 5), r(5, 5), r(2, 2), r(2, 1)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(scores[0])).toEqual([['missed', -2]]);
    expect(rowsOf(scores[3])).toEqual([['missed', -1]]);
  });

  it('Caller bonus: + 10 extra when the Caller made it', () => {
    const [, caller] = scoreRound(
      result([r(3, 2), r(5, 5), r(2, 3), r(2, 3)]),
      DEFAULT_RULE_CONFIG,
    );
    expect(caller).toMatchObject({ role: 'caller', made: true });
    expect(rowsOf(caller)).toEqual([
      ['exact', 15],
      ['caller', 10],
      ['onlyWinner', 10],
    ]);
  });

  it('Caller penalty: − 10 extra when the Caller missed', () => {
    const [, caller] = scoreRound(
      result([r(3, 3), r(5, 4), r(2, 3), r(2, 3)]),
      DEFAULT_RULE_CONFIG,
    );
    expect(rowsOf(caller)).toEqual([
      ['missed', -1],
      ['caller', -10],
    ]);
  });

  it('With bonus / penalty: ± 10 extra', () => {
    const made = scoreRound(result([r(5, 5), r(5, 5), r(2, 2), r(2, 1)]), DEFAULT_RULE_CONFIG);
    expect(made[0].role).toBe('with');
    expect(rowsOf(made[0])).toEqual([
      ['exact', 15],
      ['with', 10],
    ]);
    const missed = scoreRound(result([r(5, 4), r(5, 5), r(2, 2), r(2, 2)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(missed[0])).toEqual([
      ['missed', -1],
      ['with', -10],
      ['onlyLoser', -10],
    ]);
  });

  it('Dash made: + 33 in an Under round, + 23 in an Over round', () => {
    const seats: PerSeat<SeatResult> = [r(0, 0), r(5, 5), r(4, 4), r(3, 4)];
    const under = scoreRound(result(seats, 'under'), DEFAULT_RULE_CONFIG);
    expect(under[0].role).toBe('dash');
    expect(rowsOf(under[0])).toEqual([['dash', 33]]);
    const over = scoreRound(result(seats, 'over'), DEFAULT_RULE_CONFIG);
    expect(rowsOf(over[0])).toEqual([['dash', 23]]);
  });

  it('Dash missed: − 33 in an Under round, − 23 in an Over round (symmetric)', () => {
    const seats: PerSeat<SeatResult> = [r(0, 1), r(5, 5), r(4, 4), r(3, 3)];
    expect(rowsOf(scoreRound(result(seats, 'under'), DEFAULT_RULE_CONFIG)[0])).toEqual([
      ['dash', -33],
      ['onlyLoser', -10],
    ]);
    expect(rowsOf(scoreRound(result(seats, 'over'), DEFAULT_RULE_CONFIG)[0])).toEqual([
      ['dash', -23],
      ['onlyLoser', -10],
    ]);
  });

  it('Dash Call made / missed: ± 50, whatever the balance', () => {
    const seats: PerSeat<SeatResult> = [r(0, 0, true), r(5, 6), r(0, 2, true), r(4, 5)];
    for (const balance of ['over', 'under', 'exact'] as const) {
      const scores = scoreRound(result(seats, balance), DEFAULT_RULE_CONFIG);
      expect(scores[0].role).toBe('dashCall');
      expect(rowsOf(scores[0])).toEqual([
        ['dashCall', 50],
        ['onlyWinner', 10],
      ]);
      expect(rowsOf(scores[2])).toEqual([['dashCall', -50]]);
    }
  });

  it('only winner: + 10 extra when exactly one seat made it', () => {
    const scores = scoreRound(result([r(3, 3), r(5, 4), r(2, 3), r(2, 3)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(scores[0])).toEqual([
      ['exact', 13],
      ['onlyWinner', 10],
    ]);
    expect(scores.filter((s) => s.rows.some((row) => row.kind === 'onlyWinner'))).toHaveLength(1);
  });

  it('only loser: − 10 extra when exactly one seat missed', () => {
    const scores = scoreRound(result([r(3, 4), r(5, 5), r(2, 2), r(2, 2)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(scores[0])).toEqual([
      ['missed', -1],
      ['onlyLoser', -10],
    ]);
    expect(scores.filter((s) => s.rows.some((row) => row.kind === 'onlyLoser'))).toHaveLength(1);
  });

  it('call of 8+ made / missed: the Caller rows are doubled (and nothing else)', () => {
    const made = scoreRound(result([r(8, 3), r(8, 8), r(1, 1), r(2, 1)]), DEFAULT_RULE_CONFIG);
    expect(made[1].rows).toEqual([
      { kind: 'exact', points: 36, multiplier: 2 },
      { kind: 'caller', points: 20, multiplier: 2 },
    ]);
    // A With of a big call is not doubled.
    expect(made[0].rows).toEqual([
      { kind: 'missed', points: -5, multiplier: 1 },
      { kind: 'with', points: -10, multiplier: 1 },
    ]);
    const missed = scoreRound(result([r(2, 2), r(9, 7), r(1, 1), r(3, 3)]), DEFAULT_RULE_CONFIG);
    expect(missed[1].rows).toEqual([
      { kind: 'missed', points: -4, multiplier: 2 },
      { kind: 'caller', points: -20, multiplier: 2 },
      { kind: 'onlyLoser', points: -10, multiplier: 1 },
    ]);
    // A call of 7 is not big.
    const seven = scoreRound(result([r(2, 2), r(7, 7), r(1, 1), r(3, 3)]), DEFAULT_RULE_CONFIG);
    expect(rowsOf(seven[1])).toEqual([
      ['exact', 17],
      ['caller', 10],
    ]);
  });
});

describe('GAME_RULES §6 — edge cases and configuration', () => {
  it('scores a Dash in an `exact` round as Under (the total is not over 13)', () => {
    const seats: PerSeat<SeatResult> = [r(0, 0), r(5, 5), r(4, 4), r(3, 4)];
    expect(scoreRound(result(seats, 'exact'), DEFAULT_RULE_CONFIG)).toEqual(
      scoreRound(result(seats, 'under'), DEFAULT_RULE_CONFIG),
    );
  });

  it('gives no only-winner / only-loser rows when two or more seats made it and missed it', () => {
    const scores = scoreRound(result([r(3, 3), r(5, 5), r(2, 4), r(2, 1)]), DEFAULT_RULE_CONFIG);
    expect(scores.flatMap((s) => s.rows.map((row) => row.kind))).not.toContain('onlyWinner');
    expect(scores.flatMap((s) => s.rows.map((row) => row.kind))).not.toContain('onlyLoser');
  });

  it('reads every number from the match RuleConfig (LAM-68 house rules)', () => {
    const config = resolveRuleConfig({
      scoring: {
        exactBase: 20,
        callerBonus: 5,
        withBonus: 7,
        dashMadeUnder: 40,
        dashMadeOver: 30,
        dashMissedUnder: 11,
        dashMissedOver: 12,
        dashCall: 100,
        onlyWinnerBonus: 3,
        onlyLoserPenalty: 4,
        bigCallThreshold: 5,
        bigCallMultiplier: 3,
      },
    });
    const scores = scoreRound(result([r(0, 0), r(5, 5), r(5, 5), r(2, 3)]), config);
    expect(totals(scores)).toEqual([40, (20 + 5) * 3 + 5 * 3, 25 + 7, -1 - 4]);
    const over = scoreRound(result([r(0, 1), r(5, 5), r(0, 0, true), r(4, 7)], 'over'), config);
    expect(totals(over)).toEqual([-12, 90, 100, -3]);
  });

  it('returns a frozen, row-by-row breakdown whose total is the sum of its rows', () => {
    const scores = scoreRound(result([r(3, 4), r(5, 5), r(2, 2), r(2, 2)]), DEFAULT_RULE_CONFIG);
    expect(Object.isFrozen(scores)).toBe(true);
    for (const score of scores) {
      expect(Object.isFrozen(score.rows)).toBe(true);
      expect(score.total).toBe(score.rows.reduce((sum, row) => sum + row.points, 0));
    }
  });

  it.each<[string, RoundResult]>([
    ['a bad caller seat', result([r(3, 3), r(5, 5), r(2, 2), r(2, 3)], 'under', 4 as Seat)],
    ['a bad balance', result([r(3, 3), r(5, 5), r(2, 2), r(2, 3)], 'even' as Balance)],
    ['tricks not adding up to 13', result([r(3, 3), r(5, 5), r(2, 2), r(2, 2)])],
    ['a negative estimate', result([r(-1, 3), r(5, 5), r(2, 2), r(2, 3)])],
    ['fractional tricks', result([r(3, 2.5), r(5, 5.5), r(2, 2), r(2, 3)])],
    ['a Dash Caller with an estimate', result([r(2, 3, true), r(5, 5), r(2, 2), r(2, 3)])],
    ['a Caller who Dash Called', result([r(3, 3), r(0, 5, true), r(2, 2), r(2, 3)])],
    ['a Caller with no call', result([r(3, 3), r(0, 5), r(2, 2), r(2, 3)])],
    [
      'three seats',
      { caller: 1, balance: 'under', seats: [r(3, 3), r(5, 5), r(5, 5)] } as unknown as RoundResult,
    ],
  ])('rejects %s', (_, bad) => {
    expectEngineError(() => scoreRound(bad, DEFAULT_RULE_CONFIG), 'INVALID_ROUND_RESULT');
  });
});

// ---------------------------------------------------------------------------------------------
// Full scripted rounds through the engine: call → estimate → 13 tricks → score.
// ---------------------------------------------------------------------------------------------

interface Scenario {
  readonly name: string;
  readonly call: { readonly tricks: number; readonly trump: Trump };
  /** Seats (among 2, 3, 0) that Dash Call after seat 1 calls; the others pass. */
  readonly dashCallers?: readonly Seat[];
  /** Estimates in estimation order (seats 2, 3, 0, Dash Callers skipped). */
  readonly estimates: readonly number[];
  readonly tricks: PerSeat<number>;
  readonly balance: Balance;
  readonly totals: readonly number[];
  readonly rows: readonly ScoreRowKind[];
}

function ok(outcome: ApplyResult | EngineError): ApplyResult {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

/** Seat 1 (after dealer 0) calls, the others pass or Dash Call, then estimates and 13 tricks. */
function playScenario(scenario: Scenario, config: RuleConfig = DEFAULT_RULE_CONFIG): RoundState {
  const script = scriptTricks(scenario.tricks, 1, scenario.call.trump);
  // §3.3 — the Dash Callers say so first, before the call phase.
  let state = skipDashQuestion(createRound(0, script.hands, config), scenario.dashCallers ?? []);
  const step = (seat: Seat, action: RoundAction): void => {
    state = ok(apply(state, seat, action)).state;
  };
  step(1, { type: 'CALL', ...scenario.call });
  for (const seat of [2, 3, 0] as const) {
    if (!scenario.dashCallers?.includes(seat)) step(seat, { type: 'PASS' });
  }
  for (const tricks of scenario.estimates) {
    if (state.turn === null) throw new Error('Estimation needs a seat to move');
    step(state.turn, { type: 'ESTIMATE', tricks });
  }
  expect(state.phase).toBe('PLAYING');
  for (const [seat, card] of script.plays) step(seat, { type: 'PLAY_CARD', card });
  return state;
}

const SCENARIOS: readonly Scenario[] = [
  {
    name: 'Under: Caller and With made it, a Dash made it, one estimator is the only loser',
    call: { tricks: 5, trump: 'spades' },
    estimates: [5, 2, 0],
    tricks: [0, 5, 5, 3],
    balance: 'under',
    // seat 0: Dash under 33 · seat 1: 15 + 10 · seat 2: 15 + 10 · seat 3: −1 − 10
    totals: [33, 25, 25, -11],
    rows: ['dash', 'exact', 'caller', 'with', 'missed', 'onlyLoser'],
  },
  {
    name: 'Over: Caller and With missed, a Dash missed, one estimator is the only winner',
    call: { tricks: 6, trump: 'hearts' },
    estimates: [6, 3, 0],
    tricks: [1, 5, 4, 3],
    balance: 'over',
    // seat 0: Dash over −23 · seat 1: −1 − 10 · seat 2: −2 − 10 · seat 3: 13 + 10
    totals: [-23, -11, -12, 23],
    rows: ['dash', 'missed', 'caller', 'with', 'exact', 'onlyWinner'],
  },
  {
    name: 'Two Dash Calls (one made, one missed) and the last estimator Withs and misses',
    call: { tricks: 4, trump: 'diamonds' },
    dashCallers: [2, 3],
    estimates: [4],
    tricks: [8, 4, 0, 1],
    balance: 'under',
    // seat 0: −4 − 10 · seat 1: 14 + 10 · seat 2: +50 · seat 3: −50
    totals: [-14, 24, 50, -50],
    rows: ['missed', 'with', 'exact', 'caller', 'dashCall'],
  },
  {
    name: 'Big call of 8 made: Caller rows doubled; a missed Dash is the only loser',
    call: { tricks: 8, trump: 'spades' },
    estimates: [2, 2, 0],
    tricks: [1, 8, 2, 2],
    balance: 'under',
    // seat 0: −33 − 10 · seat 1: 18×2 + 10×2 · seats 2–3: 12
    totals: [-43, 56, 12, 12],
    rows: ['dash', 'onlyLoser', 'exact', 'caller'],
  },
  {
    name: 'Big call of 9 in Sans missed: Caller rows doubled',
    call: { tricks: 9, trump: 'sans' },
    estimates: [1, 1, 3],
    tricks: [3, 7, 1, 2],
    balance: 'over',
    // seat 0: 13 · seat 1: −2×2 − 10×2 · seat 2: 11 · seat 3: −1
    totals: [13, -24, 11, -1],
    rows: ['exact', 'missed', 'caller'],
  },
  {
    name: 'Over: a Dash made it and is the only winner; With and Caller missed',
    call: { tricks: 5, trump: 'clubs' },
    estimates: [0, 5, 4],
    tricks: [3, 6, 0, 4],
    balance: 'over',
    // seat 0: −1 · seat 1: −1 − 10 · seat 2: 23 + 10 · seat 3: −1 − 10
    totals: [-1, -11, 33, -11],
    rows: ['missed', 'caller', 'dash', 'onlyWinner', 'with'],
  },
];

describe('GAME_RULES §3–§6 — full scripted rounds with known final scores', () => {
  it.each(SCENARIOS.map((s) => [s.name, s] as const))('%s', (_, scenario) => {
    const state = playScenario(scenario);
    expect(state.phase).toBe('ENDED');
    expect(state.balance).toBe(scenario.balance);
    expect(state.tricksWon).toEqual(scenario.tricks);
    const scores = scoreRound(roundResult(state), state.config);
    expect(totals(scores)).toEqual(scenario.totals);
    const kinds = new Set(scores.flatMap((s) => s.rows.map((row) => row.kind)));
    expect([...kinds].sort()).toEqual([...scenario.rows].sort());
  });

  it('together the scenarios exercise every scoring row and both balances', () => {
    const rows = new Set(SCENARIOS.flatMap((s) => s.rows));
    expect([...rows].sort()).toEqual(
      ['caller', 'dash', 'dashCall', 'exact', 'missed', 'onlyLoser', 'onlyWinner', 'with'].sort(),
    );
    expect(new Set(SCENARIOS.map((s) => s.balance))).toEqual(new Set(['over', 'under']));
  });

  it('roundResult refuses a round that is not over', () => {
    const script = scriptTricks([4, 3, 3, 3], 1, 'spades');
    expectEngineError(
      () => roundResult(skipDashQuestion(createRound(0, script.hands))),
      'WRONG_PHASE',
    );
  });
});
