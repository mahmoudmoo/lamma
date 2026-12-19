import { SlidingWindowLimiter } from '../common/rate-limit/sliding-window-limiter';

const ONE_MINUTE_MS = 60_000;

/** Per-player budget of sticker uploads and saves (Standards §10 uploads: 10/min/user). */
export class StickerUploadLimiter extends SlidingWindowLimiter {
  constructor(limitPerMinute = 10, now?: () => number) {
    super(limitPerMinute, ONE_MINUTE_MS, now);
  }
}
