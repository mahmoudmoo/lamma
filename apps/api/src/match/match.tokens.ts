import { CryptoRng, type DealSource } from '@lamma/engine';
import { BETWEEN_ROUNDS_MS, BOT_DELAY_MAX_MS, BOT_DELAY_MIN_MS } from '@lamma/shared';

import type { Provider } from '@nestjs/common';

/** How long the runtime waits around the moves. Tests shorten every wait. */
export interface MatchTiming {
  /** GAME_RULES §8 — a bot's move takes between these two, picked at random per move. */
  readonly botDelayMinMs: number;
  readonly botDelayMaxMs: number;
  /** The result of a round stays on screen this long before the next deal. */
  readonly betweenRoundsMs: number;
  /** Replaces the room's turn timer (GAME_RULES §5.4) when set. Tests only. */
  readonly turnTimeoutMs?: number;
}

export const MATCH_TIMING = Symbol('MATCH_TIMING');
export const DEFAULT_MATCH_TIMING: Provider = {
  provide: MATCH_TIMING,
  useValue: {
    botDelayMinMs: BOT_DELAY_MIN_MS,
    botDelayMaxMs: BOT_DELAY_MAX_MS,
    betweenRoundsMs: BETWEEN_ROUNDS_MS,
  } satisfies MatchTiming,
};

/**
 * Where deals, first dealers and bot delays get their randomness. Production: the CSPRNG and
 * `crypto.randomBytes` salts (GAME_RULES §2.1), never `Math.random`. Tests may inject a seeded one.
 */
export const MATCH_RANDOMNESS = Symbol('MATCH_RANDOMNESS');
export const DEFAULT_MATCH_RANDOMNESS: Provider = {
  provide: MATCH_RANDOMNESS,
  useFactory: (): DealSource => ({ rng: new CryptoRng() }),
};
