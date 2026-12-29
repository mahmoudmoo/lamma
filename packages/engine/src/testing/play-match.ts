import { type Seat } from '../core/cards';
import { EngineError } from '../core/errors';

import type { GameAction, GameDefinition, GameEvent, GameView } from '../contract/game';
import type { DealSource } from '../core/fair-deal';
import type { Rng } from '../core/rng';

/** This many deals in a row without a score means the bots never call: a bug, not bad luck. */
const MAX_UNSCORED_DEALS = 50;
/** More moves than a round of any game here can take means the bots are stuck. */
const MAX_MOVES_PER_ROUND = 400;
/** Far more rounds than a match should take: the scores are not getting anywhere. */
const MAX_ROUNDS_PER_MATCH = 500;

/** One match for {@link playBotMatch}. */
export interface BotMatchOptions<
  TConfig,
  TState,
  TAction extends GameAction,
  TEvent extends GameEvent,
  TView extends GameView,
> {
  readonly game: GameDefinition<TConfig, TState, TAction, TEvent, TView>;
  readonly config: TConfig;
  readonly rng: Rng;
  /** The bots' move for the seat to play, from that seat's view only. */
  readonly decide: (seat: Seat, view: TView, legal: readonly TAction[]) => TAction;
  /** Called after every move with the new state and what happened. */
  readonly onMove: (state: TState, events: readonly TEvent[]) => void;
}

/**
 * Plays one full match between bots through the game contract, each deciding from its own seat view
 * (Engineering Standards §7, §10). Throws if a bot returns an illegal move, or if a round or the
 * match never ends. Test/simulation only: it deals with a seeded RNG.
 */
export function playBotMatch<
  TConfig,
  TState,
  TAction extends GameAction,
  TEvent extends GameEvent,
  TView extends GameView,
>(options: BotMatchOptions<TConfig, TState, TAction, TEvent, TView>): TState {
  const { game, rng } = options;
  const source: DealSource = {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, () => rng.randomInt(256)),
  };
  let { state } = game.start(options.config, source, rng.randomInt(4) as Seat);
  let moves = 0;
  let rounds = 0;
  let unscoredDeals = 0;
  while (game.status(state) !== 'ENDED') {
    if (game.status(state) === 'BETWEEN_ROUNDS') {
      if (unscoredDeals >= MAX_UNSCORED_DEALS) throw new Error('Bots never call');
      if (rounds >= MAX_ROUNDS_PER_MATCH) throw new Error('The match never ends');
      state = game.dealNext(state, source).state;
      moves = 0;
      continue;
    }
    const seat = game.turn(state);
    if (seat === null || ++moves > MAX_MOVES_PER_ROUND) throw new Error('Round is stuck');
    const action = options.decide(seat, game.viewFor(state, seat), game.legalActions(state, seat));
    const outcome = game.apply(state, seat, action);
    if (outcome instanceof EngineError) {
      throw new Error(`Bot at seat ${seat} made an illegal move: ${outcome.code}`);
    }
    state = outcome.state;
    options.onMove(state, outcome.events);
    if (game.status(state) === 'BETWEEN_ROUNDS') {
      const scored = game.roundLog(state, outcome.events).some(({ kind }) => kind === 'score');
      unscoredDeals = scored ? 0 : unscoredDeals + 1;
      if (scored) rounds++;
    }
  }
  return state;
}
