import { EngineError } from '../core/errors';
import { assertNoSecrets } from '../core/secrets';

import type { Rng } from '../core/rng';
import type { TarneebAction, TarneebSeatView } from './round';

/**
 * Stands in for the Tarneeb bot until LAM-73. It keeps the two promises the contract needs, a legal
 * move decided from the seat view only (TARNEEB_RULES §8), and nothing more: it opens with a minimum
 * bid in a random suit, passes once anyone has bid, and plays random legal cards. It does not judge
 * its hand or help its partner. No player can meet it: the API refuses Tarneeb rooms until LAM-74.
 *
 * Not a random bid, because random bids are mostly missed: both totals then sink forever and the
 * match never reaches its target.
 */
export function decidePlaceholderBot(
  view: TarneebSeatView,
  legal: readonly TarneebAction[],
  rng: Rng,
): TarneebAction {
  assertNoSecrets(view);
  const { minBid } = view.config;
  const sensible = legal.filter((action) => {
    if (action.type === 'PASS') return view.highestBid !== null;
    return action.type === 'PLAY_CARD' || (view.highestBid === null && action.tricks === minBid);
  });
  const action = sensible.length === 0 ? undefined : sensible.at(rng.randomInt(sensible.length));
  if (action === undefined) {
    throw new EngineError('INVALID_BOT_INPUT', `Seat ${view.seat} has no legal move to choose`);
  }
  return action;
}
