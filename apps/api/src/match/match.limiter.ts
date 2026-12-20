import { MATCH_ACTION_RATE_LIMIT, MATCH_ACTION_RATE_WINDOW_MS } from '@lamma/shared';

import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

/**
 * Per-player budget for game intents (Standards §10: 5 per second). Counted per user id rather
 * than per socket, so a second connection doesn't double it.
 */
export class MatchLimiter extends SlidingWindowLimiter {
  constructor(now?: () => number) {
    super(MATCH_ACTION_RATE_LIMIT, MATCH_ACTION_RATE_WINDOW_MS, now);
  }
}
