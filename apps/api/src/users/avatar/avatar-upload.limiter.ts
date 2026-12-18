import { SlidingWindowLimiter } from '../../common/rate-limit/sliding-window-limiter';

const ONE_MINUTE_MS = 60_000;

/**
 * Per-player budget of avatar uploads. Threat: making the API decode images non-stop and filling
 * storage (Standards §10: 10/min/user, `AVATAR_UPLOAD_RATE_LIMIT_PER_MINUTE`).
 */
export class AvatarUploadLimiter extends SlidingWindowLimiter {
  constructor(limitPerMinute: number, now?: () => number) {
    super(limitPerMinute, ONE_MINUTE_MS, now);
  }
}
