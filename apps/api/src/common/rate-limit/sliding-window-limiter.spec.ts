import { SlidingWindowLimiter } from './sliding-window-limiter';

function clock(start = 1_000_000) {
  let now = start;
  return {
    now: () => now,
    advance: (ms: number) => {
      now += ms;
    },
  };
}

describe('SlidingWindowLimiter', () => {
  it('allows `limit` hits per window and refuses the next', () => {
    const time = clock();
    const limiter = new SlidingWindowLimiter(3, 60_000, time.now);

    expect([1, 2, 3, 4].map(() => limiter.tryAcquire('u1'))).toEqual([true, true, true, false]);
  });

  it('counts each key on its own', () => {
    const limiter = new SlidingWindowLimiter(1, 60_000, clock().now);

    expect(limiter.tryAcquire('u1')).toBe(true);
    expect(limiter.tryAcquire('u2')).toBe(true);
    expect(limiter.tryAcquire('u1')).toBe(false);
  });

  it('lets a key back in once its oldest hit leaves the window, not counting refusals', () => {
    const time = clock();
    const limiter = new SlidingWindowLimiter(2, 60_000, time.now);
    limiter.tryAcquire('u1');
    time.advance(30_000);
    limiter.tryAcquire('u1');
    expect(limiter.tryAcquire('u1')).toBe(false);

    time.advance(30_000);
    expect(limiter.tryAcquire('u1')).toBe(true);
    expect(limiter.tryAcquire('u1')).toBe(false);
  });

  it('drops expired keys once many are tracked, so memory stays bounded', () => {
    const time = clock();
    const limiter = new SlidingWindowLimiter(1, 1_000, time.now);
    for (let i = 0; i < 10_000; i += 1) {
      limiter.tryAcquire(`old-${i}`);
    }
    time.advance(2_000);

    limiter.tryAcquire('fresh');

    expect(limiter.trackedKeys).toBe(1);
  });

  it('defaults to the wall clock', () => {
    expect(new SlidingWindowLimiter(1, 1_000).tryAcquire('u1')).toBe(true);
  });
});
