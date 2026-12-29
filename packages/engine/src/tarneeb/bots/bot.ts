import { EngineError } from '../../core/errors';
import { assertNoSecrets } from '../../core/secrets';
import { decideTarneebBid } from './bidding';
import { chooseTarneebCard } from './play';

import type { BotDifficulty } from '../../contract/game';
import type { Rng } from '../../core/rng';
import type { TarneebAction, TarneebSeatView } from '../round';

type PlayCard = Extract<TarneebAction, { type: 'PLAY_CARD' }>;

/** `easy` plays a random legal card one time in this many. Only in trick play, never a bid. */
const EASY_RANDOM_SHARE = 4;

/**
 * TARNEEB_RULES §8 — a bot that fills an empty Tarneeb seat, or moves for a player who timed out or
 * disconnected. It decides from the {@link TarneebSeatView} a player in its seat would get: its own
 * hand and public information. The answer is always one of `legal`.
 *
 * Deterministic at `normal`; `easy` bids exactly the same, because a random bid would spoil the round
 * for its partner and the table, and only its card play uses `rng`.
 *
 * @throws EngineError `INVALID_BOT_INPUT` if the input carries another hand (its partner's included)
 * or the deck, e.g. the round state cast to a view by mistake, or if there is no legal move.
 */
export function decideTarneebBot(
  view: TarneebSeatView,
  legal: readonly TarneebAction[],
  difficulty: BotDifficulty,
  rng: Rng,
): TarneebAction {
  assertNoSecrets(view);
  if (legal.length === 0) {
    throw new EngineError('INVALID_BOT_INPUT', `Seat ${view.seat} has no legal move to choose`);
  }
  if (view.contract === null) return decideTarneebBid(view, legal);
  if (difficulty === 'easy' && rng.randomInt(EASY_RANDOM_SHARE) === 0) {
    const random = legal.at(rng.randomInt(legal.length));
    if (random !== undefined) return random;
  }
  const cards = legal
    .filter((action): action is PlayCard => action.type === 'PLAY_CARD')
    .map(({ card }) => card);
  return { type: 'PLAY_CARD', card: chooseTarneebCard(view, cards, view.contract.trump) };
}
