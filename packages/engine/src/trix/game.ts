import { EngineError } from '../core/errors';
import { decideTrixBot } from './bots';
import { resolveTrixRuleConfig, type TrixRuleConfig } from './config';
import {
  applyTrixMatch,
  createTrixMatch,
  dealNextTrixRound,
  legalTrixActions,
  type TrixMatchEvent,
  type TrixMatchState,
  type TrixMatchView,
  trixMatchViewFor,
} from './match';
import { fromTrixSnapshot, toTrixSnapshot } from './snapshot';

import type { GameDefinition, RoundLogEntry } from '../contract/game';
import type { TrixAction } from './round';

/** What a step adds to the round log, read off its events. */
function roundLog({ round }: TrixMatchState, events: readonly TrixMatchEvent[]): RoundLogEntry[] {
  return events.flatMap((event): RoundLogEntry[] => {
    switch (event.type) {
      case 'ROUND_STARTED': {
        const { roundNumber: number, dealer, commitment } = event;
        return [{ kind: 'start', number, dealer, commitment }];
      }
      case 'DECK_REVEALED': {
        const { roundNumber: number, deckOrder, salt } = event;
        return [{ kind: 'reveal', number, deckOrder, salt }];
      }
      case 'ROUND_SCORED':
        return [
          {
            kind: 'score',
            number: event.roundNumber,
            call: {
              king: round.king,
              contract: round.contract,
              doubles: round.doubles,
              finished: round.finished,
            },
            tricks: round.tricksWon,
            scores: event.scores,
          },
        ];
      default:
        return [];
    }
  });
}

/** Trix and Trix Complex (TRIX_RULES.md) behind the game contract: four players, four totals. */
export const trixGame: GameDefinition<
  TrixRuleConfig,
  TrixMatchState,
  TrixAction,
  TrixMatchEvent,
  TrixMatchView
> = Object.freeze({
  type: 'TRIX',
  // Validated again here: through the registry the config is untyped.
  start: (config, source, firstDealer) =>
    createTrixMatch(resolveTrixRuleConfig(config), source, firstDealer),
  apply: applyTrixMatch,
  legalActions: legalTrixActions,
  viewFor: trixMatchViewFor,
  dealNext: dealNextTrixRound,
  status: (state) => state.status,
  turn: (state) => state.round.turn,
  // TRIX_RULES §9 — one timer for every move.
  turnTimeoutMs: (state) => state.config.turnTimeoutMs,
  decideBot: (view, legal, difficulty, rng) => decideTrixBot(view.round, legal, difficulty, rng),
  toSnapshot: toTrixSnapshot,
  fromSnapshot: fromTrixSnapshot,
  finalStandings: ({ totals, ranking }) => {
    if (ranking === null) throw new EngineError('MATCH_NOT_OVER', 'The match is not over');
    return { totals, ranking };
  },
  roundLog,
} satisfies GameDefinition<
  TrixRuleConfig,
  TrixMatchState,
  TrixAction,
  TrixMatchEvent,
  TrixMatchView
>);
