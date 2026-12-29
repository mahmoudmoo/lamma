import { EngineError } from '../core/errors';
import { HeuristicBot } from './bots/heuristic-bot';
import { resolveRuleConfig, type RuleConfig } from './config';
import {
  applyMatch,
  createMatch,
  dealNextRound,
  legalMatchActions,
  type MatchEvent,
  type MatchState,
  type MatchView,
  matchViewFor,
} from './match';
import { fromSnapshot, toSnapshot } from './snapshot';

import type { GameDefinition, RoundLogEntry } from '../contract/game';
import type { RoundAction } from './round';

/**
 * What a step adds to the round log, read off its events: the deal's commitment when a round
 * starts, the deck and salt when it is revealed, and the call, estimates, tricks and scores once it
 * is scored.
 */
function roundLog(state: MatchState, events: readonly MatchEvent[]): RoundLogEntry[] {
  const entries: RoundLogEntry[] = [];
  for (const event of events) {
    switch (event.type) {
      case 'ROUND_STARTED':
        entries.push({
          kind: 'start',
          number: event.roundNumber,
          dealer: event.dealer,
          commitment: event.commitment,
        });
        break;
      case 'DECK_REVEALED':
        entries.push({
          kind: 'reveal',
          number: event.roundNumber,
          deckOrder: event.deckOrder,
          salt: event.salt,
        });
        break;
      case 'ROUND_SCORED': {
        const { round } = state;
        entries.push({
          kind: 'score',
          number: event.roundNumber,
          call: { caller: round.caller, contract: round.contract },
          estimates: round.seats.map((seat) => seat.estimate),
          tricks: round.tricksWon,
          scores: event.scores,
        });
        break;
      }
      default:
        break;
    }
  }
  return entries;
}

/** Estimation (GAME_RULES.md) behind the game contract: every seat plays and scores for itself. */
export const estimationGame: GameDefinition<
  RuleConfig,
  MatchState,
  RoundAction,
  MatchEvent,
  MatchView
> = Object.freeze({
  type: 'ESTIMATION',
  // Validated again here: through the registry the config is untyped.
  start: (config, source, firstDealer) =>
    createMatch(resolveRuleConfig(config), source, firstDealer),
  apply: applyMatch,
  legalActions: legalMatchActions,
  viewFor: matchViewFor,
  dealNext: dealNextRound,
  status: (state) => state.status,
  turn: (state) => (state.status === 'IN_ROUND' ? state.round.turn : null),
  // GAME_RULES §5.4 — the room's turn timer.
  turnTimeoutMs: (state) => state.config.turnTimeoutMs,
  // GAME_RULES §8 — the bot decides from the round part of its own seat view.
  decideBot: (view, legal, difficulty, rng) =>
    new HeuristicBot(difficulty).decide(view.round, legal, rng),
  toSnapshot,
  fromSnapshot,
  // GAME_RULES §7 — `ranking` is set exactly when the match has ended.
  finalStandings: ({ totals, ranking }) => {
    if (ranking === null) throw new EngineError('MATCH_NOT_OVER', 'The match is not over');
    return { totals, ranking };
  },
  roundLog,
} satisfies GameDefinition<RuleConfig, MatchState, RoundAction, MatchEvent, MatchView>);
