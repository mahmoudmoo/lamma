import { EngineError } from '../errors';

import type { Rng } from '../rng';
import type { RoundAction, SeatView } from '../round';

/** How hard a bot plays. `easy` sometimes plays a random legal card, never a random call (LAM-57). */
export type BotDifficulty = 'easy' | 'normal';

/**
 * A bot fills an empty seat or plays for a timed-out / disconnected player (GAME_RULES §5.4, §8).
 * It decides from the same {@link SeatView} a human gets: its own hand and public state only
 * (Engineering Standards §10). `legal` is `legalActions(state, seat)` and must not be empty; the
 * answer is always one of its entries.
 */
export interface Bot {
  decide(view: SeatView, legal: readonly RoundAction[], rng: Rng): RoundAction;
}

/** Fields of the server's state that must never reach a bot (other hands and the deck secret). */
const SECRET_FIELDS = ['hands', 'deal', 'deckOrder', 'salt'] as const;

/**
 * Runtime half of "a bot only gets its seat view" (the type is the other half): throws if the input
 * carries another seat's cards or the deck, e.g. a `RoundState` cast to `SeatView` by mistake.
 */
export function assertSeatViewOnly(view: SeatView): void {
  for (const field of SECRET_FIELDS) {
    if (Object.hasOwn(view, field)) {
      throw new EngineError('INVALID_BOT_INPUT', `A bot must only get a seat view, got "${field}"`);
    }
  }
}

/** Checks the bot's input: a pure seat view and at least one legal move. */
export function checkBotInput(view: SeatView, legal: readonly RoundAction[]): void {
  assertSeatViewOnly(view);
  if (legal.length === 0) {
    throw new EngineError('INVALID_BOT_INPUT', `Seat ${view.seat} has no legal move to choose`);
  }
}
