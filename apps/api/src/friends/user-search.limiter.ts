import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

const ONE_MINUTE_MS = 60_000;

/**
 * Per-player budget of username searches. Threat: scraping every username by walking prefixes
 * (Standards §10: 30/min/user, `SEARCH_RATE_LIMIT_PER_MINUTE`). Counted per user id, so players
 * behind one shared IP do not starve each other.
 */
export class UserSearchLimiter extends SlidingWindowLimiter {
  constructor(limitPerMinute: number, now?: () => number) {
    super(limitPerMinute, ONE_MINUTE_MS, now);
  }
}
