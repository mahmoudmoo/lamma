import { EngineError } from '../core/errors';
import { decideTarneebBot } from './bots';
import { resolveTarneebRuleConfig, type TarneebRuleConfig } from './config';
import {
  applyTarneebMatch,
  createTarneebMatch,
  dealNextTarneebRound,
  legalTarneebActions,
  type TarneebMatchEvent,
  type TarneebMatchState,
  type TarneebMatchView,
  tarneebMatchViewFor,
} from './match';
import { fromTarneebSnapshot, toTarneebSnapshot } from './snapshot';

import type { GameDefinition, RoundLogEntry } from '../contract/game';
import type { TarneebAction } from './round';

/** What a step adds to the round log, read off its events. Tricks and scores are per team. */
function roundLog(
  { round }: TarneebMatchState,
  events: readonly TarneebMatchEvent[],
): RoundLogEntry[] {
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
            call: { buyer: round.buyer, contract: round.contract },
            tricks: round.teamTricks,
            scores: event.scores,
          },
        ];
      default:
        return [];
    }
  });
}

/** Partnership Tarneeb (TARNEEB_RULES.md) behind the game contract: two teams, two totals. */
export const tarneebGame: GameDefinition<
  TarneebRuleConfig,
  TarneebMatchState,
  TarneebAction,
  TarneebMatchEvent,
  TarneebMatchView
> = Object.freeze({
  type: 'TARNEEB',
  // Validated again here: through the registry the config is untyped.
  start: (config, source, firstDealer) =>
    createTarneebMatch(resolveTarneebRuleConfig(config), source, firstDealer),
  apply: applyTarneebMatch,
  legalActions: legalTarneebActions,
  viewFor: tarneebMatchViewFor,
  dealNext: dealNextTarneebRound,
  status: (state) => state.status,
  turn: (state) => state.round.turn,
  // TARNEEB_RULES §5.6 — one timer for a bid and for a card.
  turnTimeoutMs: (state) => state.config.turnTimeoutMs,
  // TARNEEB_RULES §8 — the bot decides from the round part of its own seat view.
  decideBot: (view, legal, difficulty, rng) => decideTarneebBot(view.round, legal, difficulty, rng),
  toSnapshot: toTarneebSnapshot,
  fromSnapshot: fromTarneebSnapshot,
  finalStandings: ({ totals, ranking }) => {
    if (ranking === null) throw new EngineError('MATCH_NOT_OVER', 'The match is not over');
    return { totals, ranking };
  },
  roundLog,
} satisfies GameDefinition<
  TarneebRuleConfig,
  TarneebMatchState,
  TarneebAction,
  TarneebMatchEvent,
  TarneebMatchView
>);
