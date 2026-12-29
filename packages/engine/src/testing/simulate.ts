import { type Seat } from '../core/cards';
import { EngineError } from '../core/errors';
import { type PerSeat, seatValue } from '../core/seats';
import { HeuristicBot } from '../estimation/bots/heuristic-bot';
import { DEFAULT_RULE_CONFIG, type RuleConfig } from '../estimation/config';
import {
  applyMatch,
  createMatch,
  dealNextRound,
  legalMatchActions,
  type MatchState,
} from '../estimation/match';
import { viewFor } from '../estimation/round';
import { SeededRng } from './seeded-rng';

import type { DealSource } from '../core/fair-deal';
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

/** A redeal loop this long means the bots never call: a bug, not bad luck. */
const MAX_REDEALS_PER_ROUND = 50;
/** More moves than a round can take (calls + 13 estimates + 52 cards) means the bots are stuck. */
const MAX_MOVES_PER_ROUND = 400;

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
  const source: DealSource = {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, () => rng.randomInt(256)),
  };
  const hits = [0, 0, 0, 0];
  let rounds = 0;
  let redeals = 0;
  let moves = 0;

  for (let game = 0; game < options.games; game++) {
    let match: MatchState = createMatch(config, source, rng.randomInt(4) as Seat).state;
    let roundMoves = 0;
    while (match.status !== 'ENDED') {
      if (match.status === 'BETWEEN_ROUNDS') {
        if (match.redeals >= MAX_REDEALS_PER_ROUND) throw new Error('Bots never call');
        match = dealNextRound(match, source).state;
        roundMoves = 0;
        continue;
      }
      const seat = match.round.turn;
      if (seat === null || ++roundMoves > MAX_MOVES_PER_ROUND) throw new Error('Round is stuck');
      const action = seatValue(bots, seat).decide(
        viewFor(match.round, seat),
        legalMatchActions(match, seat),
        rng,
      );
      const outcome = applyMatch(match, seat, action);
      if (outcome instanceof EngineError) {
        throw new Error(`Bot at seat ${seat} made an illegal move: ${outcome.code}`);
      }
      moves++;
      if (outcome.state.round.phase === 'REDEAL') redeals++;
      if (outcome.state.history.length > match.history.length) {
        rounds++;
        const seats = outcome.state.history.at(-1)?.result.seats ?? [];
        seats.forEach((result, s) => {
          if (result.tricks === result.estimate) hits.splice(s, 1, (hits.at(s) ?? 0) + 1);
        });
      }
      match = outcome.state;
    }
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
