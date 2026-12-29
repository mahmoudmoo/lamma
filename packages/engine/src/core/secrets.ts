import { EngineError } from './errors';

/** Fields of the server's state that must never reach a bot (other hands and the deck secret). */
export const SECRET_FIELDS = ['hands', 'deal', 'deckOrder', 'salt'] as const;

/**
 * Throws if a bot's input carries another seat's cards or the deck of the live deal (Engineering
 * Standards §10). Threat: the server state cast to a view by mistake would let a bot see every hand.
 * Every game's bot calls this on the round view it decides from.
 */
export function assertNoSecrets(view: object): void {
  for (const field of SECRET_FIELDS) {
    if (Object.hasOwn(view, field)) {
      throw new EngineError('INVALID_BOT_INPUT', `A bot must only get a seat view, got "${field}"`);
    }
  }
}
