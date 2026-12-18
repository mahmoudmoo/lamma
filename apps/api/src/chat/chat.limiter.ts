import { CHAT_RATE_LIMIT, CHAT_RATE_WINDOW_MS } from '@lamma/shared';

import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

/**
 * Per-player chat budget (Standards §10: 10 messages per 10 s). Counted per user id rather than
 * per socket, so opening a second connection doesn't double it.
 */
export class ChatLimiter extends SlidingWindowLimiter {
  constructor(now?: () => number) {
    super(CHAT_RATE_LIMIT, CHAT_RATE_WINDOW_MS, now);
  }
}
