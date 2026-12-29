// Bot-vs-bot simulation (LAM-57, LAM-73, Engineering Standards §7): plays seeded matches between four
// normal bots from their own seat views and prints how well they do.
//   pnpm --filter @lamma/engine simulate --games 1000 [--seed 2026] [--min-hit-rate 0.25]
//   pnpm --filter @lamma/engine simulate --game tarneeb --games 1000 [--seed 2026]
//        [--min-made-rate 0.75] [--max-rounds 30]
// Exits 1 if a bot makes an illegal move, a round or match gets stuck, or a limit is not met:
//   Estimation  --min-hit-rate   share of estimates landed on exactly
//   Tarneeb     --min-made-rate  share of winning bids made · --max-rounds  longest match allowed
import { performance } from 'node:perf_hooks';
import process from 'node:process';
import { URL } from 'node:url';
import { parseArgs } from 'node:util';

const { values } = parseArgs({
  options: {
    game: { type: 'string', default: 'estimation' },
    games: { type: 'string', default: '1000' },
    seed: { type: 'string', default: '2026' },
    'min-hit-rate': { type: 'string' },
    'min-made-rate': { type: 'string' },
    'max-rounds': { type: 'string' },
  },
});

function fail(message) {
  process.stderr.write(`${message}\n`);
  process.exit(1);
}

/** The number given for `name`, or undefined without one. A typo must not switch a limit off. */
function numberOption(name) {
  const text = new Map(Object.entries(values)).get(name);
  if (text === undefined) return undefined;
  const value = Number(text);
  if (text.trim() === '' || !Number.isFinite(value))
    fail(`--${name} needs a number, got "${text}"`);
  return value;
}

/** Stops on a limit of the other game, which would otherwise be ignored in silence. */
function refuse(...names) {
  for (const name of names) {
    if (numberOption(name) !== undefined) fail(`--${name} does not apply to ${values.game}`);
  }
}

const games = numberOption('games');
const seed = numberOption('seed');
const percent = (rate) => `${(rate * 100).toFixed(1)} %`;

// Loaded from the build output (run `tsup` first; the `simulate` script does).
const { simulateBots, simulateTarneebBots } = await import(
  new URL('../dist/testing.js', import.meta.url).href
);

/** Runs one simulation: its report, and the summary line both games share. */
function run(simulate) {
  const started = performance.now();
  const report = simulate({ games, seed });
  const seconds = ((performance.now() - started) / 1000).toFixed(1);
  const { rounds, redeals, moves } = report;
  const summary = `Games: ${report.games} (seed ${seed}) · rounds: ${rounds} · redeals: ${redeals} · moves: ${moves} · ${seconds} s`;
  return { report, summary };
}

const print = (lines) => process.stdout.write(`${lines.join('\n')}\n`);

function estimation() {
  refuse('min-made-rate', 'max-rounds');
  const { report, summary } = run(simulateBots);
  print([
    summary,
    ...report.exactHitRate.map((rate, seat) => `Seat ${seat} exact-hit rate: ${percent(rate)}`),
    `Overall exact-hit rate: ${percent(report.overallExactHitRate)}`,
  ]);
  const minimum = numberOption('min-hit-rate') ?? 0;
  if (report.overallExactHitRate < minimum) fail(`Exact-hit rate below ${percent(minimum)}`);
}

function tarneeb() {
  refuse('min-hit-rate');
  const { report, summary } = run(simulateTarneebBots);
  const { average, median, longest } = report.matchRounds;
  print([
    summary,
    `Bids made: ${percent(report.madeRate)}`,
    ...report.bids.map(({ bid, bought, made }) => `  bid ${bid}: ${made} of ${bought} made`),
    `Rounds per match: average ${average.toFixed(1)} · median ${median} · longest ${longest}`,
    `Matches won: team 0 ${report.wins[0]} · team 1 ${report.wins[1]}`,
  ]);
  const minimum = numberOption('min-made-rate') ?? 0;
  if (report.madeRate < minimum) fail(`Bids made below ${percent(minimum)}`);
  const maximum = numberOption('max-rounds') ?? Infinity;
  if (longest > maximum) fail(`A match took ${longest} rounds, more than ${maximum}`);
}

if (values.game === 'estimation') estimation();
else if (values.game === 'tarneeb') tarneeb();
else fail(`Unknown game "${values.game}": use estimation or tarneeb`);
