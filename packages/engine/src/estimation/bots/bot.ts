import { EngineError } from '../../core/errors';
import { assertNoSecrets } from '../../core/secrets';

import type { Rng } from '../../core/rng';
import type { RoundAction, SeatView } from '../round';

/**
 * A bot fills an empty seat or plays for a timed-out / disconnected player (GAME_RULES §5.4, §8).
 * It decides from the same {@link SeatView} a human gets: its own hand and public state only
 * (Engineering Standards §10). `legal` is `legalActions(state, seat)` and must not be empty; the
 * answer is always one of its entries.
 */
export interface Bot {
  decide(view: SeatView, legal: readonly RoundAction[], rng: Rng): RoundAction;
}

/**
 * Runtime half of "a bot only gets its seat view" (the type is the other half): throws if the input
 * carries another seat's cards or the deck, e.g. a `RoundState` cast to `SeatView` by mistake.
 */
export function assertSeatViewOnly(view: SeatView): void {
  assertNoSecrets(view);
}

/** Checks the bot's input: a pure seat view and at least one legal move. */
export function checkBotInput(view: SeatView, legal: readonly RoundAction[]): void {
  assertSeatViewOnly(view);
  if (legal.length === 0) {
    throw new EngineError('INVALID_BOT_INPUT', `Seat ${view.seat} has no legal move to choose`);
  }
}
