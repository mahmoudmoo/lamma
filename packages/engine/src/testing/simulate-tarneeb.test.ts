import { resolveTarneebRuleConfig } from '../tarneeb/config';
import { simulateTarneebBots, tarneebBot, type TarneebSimulationBot } from './simulate-tarneeb';

const normal = tarneebBot('normal');
const easy = tarneebBot('easy');

describe('simulateTarneebBots (TARNEEB_RULES §8, Engineering Standards §7)', () => {
  // The full 1 000-match run is a CI step (`simulate --game tarneeb`, build job), without the
  // coverage instrumentation that makes it slow. This seeded sample checks the same limits.
  it('plays 60 matches to 31: at least 3 of 4 bids are made and no match drags on', () => {
    const report = simulateTarneebBots({ games: 60, seed: 2026 });
    expect(report.games).toBe(60);
    expect(report.madeRate).toBeGreaterThanOrEqual(0.75);
    expect(report.matchRounds.average).toBeLessThanOrEqual(10);
    expect(report.matchRounds.longest).toBeLessThanOrEqual(30);
    expect(report.matchRounds.median).toBeLessThanOrEqual(report.matchRounds.longest);
    expect(report.bids.reduce((sum, { bought }) => sum + bought, 0)).toBe(report.rounds);
    expect(report.wins[0] + report.wins[1]).toBe(60);
  }, 60_000);

  it('is deterministic for a seed', () => {
    const run = () =>
      simulateTarneebBots({ games: 3, seed: 7, bots: [easy, normal, easy, normal] });
    expect(run()).toEqual(run());
  });

  it('normal bots beat easy ones, from either side of the table', () => {
    const asFirst = simulateTarneebBots({ games: 60, seed: 3, bots: [normal, easy, normal, easy] });
    const asSecond = simulateTarneebBots({
      games: 60,
      seed: 3,
      bots: [easy, normal, easy, normal],
    });
    expect(asFirst.wins[0]).toBeGreaterThan(asFirst.wins[1]);
    expect(asSecond.wins[1]).toBeGreaterThan(asSecond.wins[0]);
  }, 60_000);

  it('reports a bot that returns an illegal move', () => {
    const cheat: TarneebSimulationBot = () => ({ type: 'BID', tricks: 99, trump: 'spades' });
    expect(() =>
      simulateTarneebBots({ games: 1, seed: 1, bots: [cheat, cheat, cheat, cheat] }),
    ).toThrow(/illegal move/);
  });

  it('stops when the bots never bid (endless redeals)', () => {
    const passer: TarneebSimulationBot = () => ({ type: 'PASS' });
    expect(() =>
      simulateTarneebBots({ games: 1, seed: 1, bots: [passer, passer, passer, passer] }),
    ).toThrow(/never call/);
  });

  it('stops a match whose totals keep falling: bots that overbid never reach the target', () => {
    const overbid: TarneebSimulationBot = (view, legal, rng) =>
      legal.find((action) => action.type === 'BID' && action.tricks === 13) ??
      normal(view, legal, rng);
    expect(() =>
      simulateTarneebBots({
        games: 1,
        seed: 1,
        config: resolveTarneebRuleConfig({ targetScore: 1_000 }),
        bots: [overbid, overbid, overbid, overbid],
      }),
    ).toThrow(/never ends/);
  }, 60_000);

  it('reports zeros when no match is played', () => {
    expect(simulateTarneebBots({ games: 0, seed: 1 })).toMatchObject({
      madeRate: 0,
      matchRounds: { average: 0, median: 0, longest: 0 },
    });
  });
});
