// Bot-vs-bot simulation (LAM-57, Engineering Standards §7): plays seeded matches between four
// HeuristicBots from their own seat views and prints how often each lands exactly on its estimate.
//   pnpm --filter @lamma/engine simulate --games 1000 [--seed 2026] [--min-hit-rate 0.25]
// Exits 1 if a bot makes an illegal move, a round gets stuck, or the hit rate is below the minimum.
import { performance } from 'node:perf_hooks';
import process from 'node:process';
import { URL } from 'node:url';
import { parseArgs } from 'node:util';

const { values } = parseArgs({
  options: {
    games: { type: 'string', default: '1000' },
    seed: { type: 'string', default: '2026' },
    'min-hit-rate': { type: 'string', default: '0' },
  },
});
const games = Number(values.games);
const seed = Number(values.seed);
const minHitRate = Number(values['min-hit-rate']);

// Loaded from the build output (run `tsup` first; the `simulate` script does).
const { simulateBots } = await import(new URL('../dist/testing.js', import.meta.url).href);

const started = performance.now();
const report = simulateBots({ games, seed });
const seconds = ((performance.now() - started) / 1000).toFixed(1);
const percent = (rate) => `${(rate * 100).toFixed(1)} %`;

process.stdout.write(
  [
    `Games: ${report.games} (seed ${seed}) · rounds: ${report.rounds} · redeals: ${report.redeals} · moves: ${report.moves} · ${seconds} s`,
    ...report.exactHitRate.map((rate, seat) => `Seat ${seat} exact-hit rate: ${percent(rate)}`),
    `Overall exact-hit rate: ${percent(report.overallExactHitRate)}`,
    '',
  ].join('\n'),
);

if (report.overallExactHitRate < minHitRate) {
  process.stderr.write(`Exact-hit rate below ${percent(minHitRate)}\n`);
  process.exit(1);
}
