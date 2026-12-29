import { type PerSeat, seatValue } from '../core/seats';
import { HeuristicBot } from '../estimation/bots/heuristic-bot';
import { DEFAULT_RULE_CONFIG, type RuleConfig } from '../estimation/config';
import { estimationGame } from '../estimation/game';
import { playBotMatch } from './play-match';
import { SeededRng } from './seeded-rng';

import type { Bot } from '../estimation/bots/bot';

/** Options for {@link simulateBots}. */
export interface SimulationOptions {
  /** Number of full matches to play. */
  readonly games: number;
  /** Seed of the deals and of the bots' randomness: the same seed gives the same report. */
  readonly seed: number;
  readonly config?: RuleConfig;
  /** One bot per seat; four normal {@link HeuristicBot}s by default. */
  readonly bots?: PerSeat<Bot>;
}

/** What a bot-vs-bot simulation found. */
export interface SimulationReport {
  readonly games: number;
  /** Rounds played to the end (redeals not counted). */
  readonly rounds: number;
  /** GAME_RULES §3.6 — deals where all four passed. */
  readonly redeals: number;
  readonly moves: number;
  /** Per seat: rounds in which it took exactly its estimate (its call, or 0 for a Dash Call). */
  readonly exactHits: PerSeat<number>;
  /** Per seat: exact hits / rounds. */
  readonly exactHitRate: PerSeat<number>;
  /** All seats together: exact hits / (rounds × 4). */
  readonly overallExactHitRate: number;
}

/**
 * Plays `games` full matches between bots from their own seat views only (GAME_RULES §8, Engineering
 * Standards §7). Throws if a bot returns an illegal move or a round never ends. Test/simulation
 * only: it deals with a seeded RNG.
 */
export function simulateBots(options: SimulationOptions): SimulationReport {
  const config = options.config ?? DEFAULT_RULE_CONFIG;
  const bots: PerSeat<Bot> = options.bots ?? [
    new HeuristicBot(),
    new HeuristicBot(),
    new HeuristicBot(),
    new HeuristicBot(),
  ];
  const rng = new SeededRng(options.seed);
  const hits = [0, 0, 0, 0];
  let rounds = 0;
  let redeals = 0;
  let moves = 0;

  for (let game = 0; game < options.games; game++) {
    playBotMatch({
      game: estimationGame,
      config,
      rng,
      decide: (seat, view, legal) => seatValue(bots, seat).decide(view.round, legal, rng),
      onMove: ({ history }, events) => {
        moves++;
        if (events.some(({ type }) => type === 'REDEAL')) redeals++;
        if (!events.some(({ type }) => type === 'ROUND_SCORED')) return;
        rounds++;
        const seats = history.at(-1)?.result.seats ?? [];
        seats.forEach((result, s) => {
          if (result.tricks === result.estimate) hits.splice(s, 1, (hits.at(s) ?? 0) + 1);
        });
      },
    });
  }
  const exactHits = hits as unknown as PerSeat<number>;
  const rate = (n: number): number => (rounds === 0 ? 0 : n / rounds);
  return {
    games: options.games,
    rounds,
    redeals,
    moves,
    exactHits,
    exactHitRate: exactHits.map(rate) as unknown as PerSeat<number>,
    overallExactHitRate: rate(hits.reduce((sum, n) => sum + n, 0)) / 4,
  };
}
