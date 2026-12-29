import { type PerSeat, seatValue } from '../core/seats';
import { decideTarneebBot } from '../tarneeb/bots';
import { DEFAULT_TARNEEB_RULE_CONFIG, type TarneebRuleConfig } from '../tarneeb/config';
import { tarneebGame } from '../tarneeb/game';
import { type PerTeam, teamOf, teamValue } from '../tarneeb/teams';
import { playBotMatch } from './play-match';
import { SeededRng } from './seeded-rng';

import type { Rng } from '../core/rng';
import type { TarneebAction, TarneebSeatView } from '../tarneeb/round';

/** One seat's bot in a simulation. */
export type TarneebSimulationBot = (
  view: TarneebSeatView,
  legal: readonly TarneebAction[],
  rng: Rng,
) => TarneebAction;

/** A bot of the game itself, at one level. */
export const tarneebBot =
  (difficulty: 'easy' | 'normal'): TarneebSimulationBot =>
  (view, legal, rng) =>
    decideTarneebBot(view, legal, difficulty, rng);

/** Options for {@link simulateTarneebBots}. */
export interface TarneebSimulationOptions {
  /** Number of full matches to play. */
  readonly games: number;
  /** Seed of the deals and of the bots' randomness: the same seed gives the same report. */
  readonly seed: number;
  readonly config?: TarneebRuleConfig;
  /** One bot per seat; four `normal` ones by default. */
  readonly bots?: PerSeat<TarneebSimulationBot>;
}

/** How often one number was the winning bid, and how often it was made. */
export interface TarneebBidCount {
  readonly bid: number;
  readonly bought: number;
  readonly made: number;
}

/** What a bot-vs-bot Tarneeb simulation found. */
export interface TarneebSimulationReport {
  readonly games: number;
  /** Rounds played to the end (redeals not counted). */
  readonly rounds: number;
  /** TARNEEB_RULES §3.6 — deals where all four passed. */
  readonly redeals: number;
  readonly moves: number;
  /** Rounds whose Buyer's team took at least its bid / rounds. */
  readonly madeRate: number;
  /** Per winning number, lowest first. */
  readonly bids: readonly TarneebBidCount[];
  /** TARNEEB_RULES §7 — rounds a match took to reach the target score. */
  readonly matchRounds: {
    readonly average: number;
    readonly median: number;
    readonly longest: number;
  };
  /** Matches won by each team. */
  readonly wins: PerTeam<number>;
}

/**
 * Plays `games` full Tarneeb matches between bots from their own seat views only (TARNEEB_RULES §8,
 * Engineering Standards §7). Throws if a bot returns an illegal move, or if a round or a match never
 * ends: bots that miss most of their bids push both totals down and would never reach the target.
 */
export function simulateTarneebBots(options: TarneebSimulationOptions): TarneebSimulationReport {
  const config = options.config ?? DEFAULT_TARNEEB_RULE_CONFIG;
  const normal = tarneebBot('normal');
  const bots = options.bots ?? [normal, normal, normal, normal];
  const rng = new SeededRng(options.seed);
  const lengths: number[] = [];
  const bids = new Map<number, TarneebBidCount>();
  let redeals = 0;
  let moves = 0;
  let firstTeamWins = 0;

  for (let game = 0; game < options.games; game++) {
    const { history, totals } = playBotMatch({
      game: tarneebGame,
      config,
      rng,
      decide: (seat, view, legal) => seatValue(bots, seat)(view.round, legal, rng),
      onMove: (_state, events) => {
        moves++;
        if (events.some(({ type }) => type === 'REDEAL')) redeals++;
      },
    });
    lengths.push(history.length);
    if (totals[0] > totals[1]) firstTeamWins++;
    for (const { result } of history) {
      const { buyer, contract, teamTricks } = result;
      const made = teamValue(teamTricks, teamOf(buyer)) >= contract.tricks ? 1 : 0;
      const count = bids.get(contract.tricks) ?? { bid: contract.tricks, bought: 0, made: 0 };
      bids.set(count.bid, { ...count, bought: count.bought + 1, made: count.made + made });
    }
  }
  lengths.sort((a, b) => a - b);
  const rounds = lengths.reduce((sum, n) => sum + n, 0);
  const made = [...bids.values()].reduce((sum, count) => sum + count.made, 0);
  return {
    games: options.games,
    rounds,
    redeals,
    moves,
    madeRate: rounds === 0 ? 0 : made / rounds,
    bids: [...bids.values()].sort((a, b) => a.bid - b.bid),
    matchRounds: {
      average: options.games === 0 ? 0 : rounds / options.games,
      median: lengths.at(Math.floor(lengths.length / 2)) ?? 0,
      longest: lengths.at(-1) ?? 0,
    },
    wins: [firstTeamWins, options.games - firstTeamWins],
  };
}
