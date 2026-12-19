import { STICKER_RATE_LIMIT, STICKER_RATE_WINDOW_MS } from '@lamma/shared';

import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

/** Per-player sticker budget at the table (Standards §10: 5 per 10 s), across connections. */
export class StickerSendLimiter extends SlidingWindowLimiter {
  constructor(now?: () => number) {
    super(STICKER_RATE_LIMIT, STICKER_RATE_WINDOW_MS, now);
  }
}
