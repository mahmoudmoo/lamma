/** Beyond this many tracked keys, a hit also drops keys whose window has fully passed. */
const SWEEP_THRESHOLD = 10_000;

/**
 * An in-memory sliding-window rate limit keyed by anything (usually a user id): at most `limit`
 * hits per `windowMs`. In memory is enough for the single v1 API instance (Standards §9).
 *
 * Used for budgets counted per player rather than per IP (the global throttler's key), such as
 * username search (Standards §10: 30/min/user).
 */
export class SlidingWindowLimiter {
  private readonly hits = new Map<string, number[]>();

  constructor(
    private readonly limit: number,
    private readonly windowMs: number,
    private readonly now: () => number = Date.now,
  ) {}

  /**
   * Counts one hit for `key` and says whether it fits the budget. A refused hit is not counted,
   * so a client that keeps retrying is let back in once its oldest hit leaves the window.
   */
  tryAcquire(key: string): boolean {
    const now = this.now();
    const windowStart = now - this.windowMs;
    const recent = (this.hits.get(key) ?? []).filter((at) => at > windowStart);
    if (recent.length >= this.limit) {
      this.hits.set(key, recent);
      return false;
    }
    recent.push(now);
    this.hits.set(key, recent);
    if (this.hits.size > SWEEP_THRESHOLD) {
      this.sweep(windowStart);
    }
    return true;
  }

  /** Number of keys currently tracked (memory bound check in tests). */
  get trackedKeys(): number {
    return this.hits.size;
  }

  private sweep(windowStart: number): void {
    for (const [key, hits] of this.hits) {
      const last = hits.at(-1);
      if (last === undefined || last <= windowStart) {
        this.hits.delete(key);
      }
    }
  }
}
