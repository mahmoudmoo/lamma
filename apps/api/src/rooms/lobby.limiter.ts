import { LOBBY_ACTION_RATE_LIMIT, LOBBY_ACTION_RATE_WINDOW_MS } from '@lamma/shared';

import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

/**
 * Per-player budget for lobby events (LAM-67: 20 per 10 s), so a player can't resend invitations
 * or flip seats and readiness as fast as the socket allows. Counted per user id rather than per
 * socket, so a second connection doesn't double it.
 */
export class LobbyLimiter extends SlidingWindowLimiter {
  constructor(now?: () => number) {
    super(LOBBY_ACTION_RATE_LIMIT, LOBBY_ACTION_RATE_WINDOW_MS, now);
  }
}
