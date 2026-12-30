import { assert, constantFrom, integer, property, tuple } from 'fast-check';

import { HeuristicBot } from '../estimation/bots/heuristic-bot';
import { resolveRuleConfig } from '../estimation/config';
import { simulateBots } from './simulate';

import type { PerSeat } from '../core/seats';
import type { Bot } from '../estimation/bots/bot';
import type { RoundAction } from '../estimation/round';

const quick = resolveRuleConfig({ rounds: 2 });

describe('simulateBots (Engineering Standards §7 — bots)', () => {
  // The full 1 000-game run is a CI step (`pnpm --filter @lamma/engine simulate`, build job): under
  // coverage instrumentation it takes minutes. This seeded sample checks the same thresholds.
  it('plays 20 seeded bot-vs-bot matches without errors, landing exactly on ≥ 25 % of estimates', () => {
    const report = simulateBots({ games: 20, seed: 2026 });
    expect(report.games).toBe(20);
    expect(report.rounds).toBe(20 * 18);
    expect(report.overallExactHitRate).toBeGreaterThanOrEqual(0.25);
    for (const rate of report.exactHitRate) expect(rate).toBeGreaterThanOrEqual(0.25);
  }, 60_000);

  it('is deterministic for a seed', () => {
    expect(simulateBots({ games: 3, seed: 7, config: quick })).toEqual(
      simulateBots({ games: 3, seed: 7, config: quick }),
    );
  });

  it('bots never return an illegal move, whatever the mix of difficulties (property)', () => {
    const difficulty = constantFrom('easy' as const, 'normal' as const);
    assert(
      property(
        integer({ min: 0, max: 2 ** 31 }),
        tuple(difficulty, difficulty, difficulty, difficulty),
        (seed, levels) => {
          const bots = levels.map((level) => new HeuristicBot(level)) as unknown as PerSeat<Bot>;
          // simulateBots throws on any illegal move or stuck round.
          const report = simulateBots({ games: 1, seed, config: quick, bots });
          expect(report.rounds).toBe(2);
        },
      ),
      { numRuns: 40 },
    );
  });

  it('reports a bot that returns an illegal move', () => {
    const cheat: Bot = { decide: (): RoundAction => ({ type: 'ESTIMATE', tricks: 99 }) };
    expect(() =>
      simulateBots({ games: 1, seed: 1, config: quick, bots: [cheat, cheat, cheat, cheat] }),
    ).toThrow(/illegal move/);
  });

  it('stops when the bots never call (endless redeals)', () => {
    const passer: Bot = {
      decide: (view): RoundAction => ({
        type: view.phase === 'DASH_CALLING' ? 'NO_DASH_CALL' : 'PASS',
      }),
    };
    expect(() =>
      simulateBots({ games: 1, seed: 1, config: quick, bots: [passer, passer, passer, passer] }),
    ).toThrow(/never call/);
  });

  it('reports a zero rate when no game is played', () => {
    expect(simulateBots({ games: 0, seed: 1 }).overallExactHitRate).toBe(0);
  });
});
