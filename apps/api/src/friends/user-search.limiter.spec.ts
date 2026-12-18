import { UserSearchLimiter } from './user-search.limiter';

describe('UserSearchLimiter', () => {
  it('counts searches per player over one minute', () => {
    let now = 0;
    const limiter = new UserSearchLimiter(2, () => now);

    expect([limiter.tryAcquire('u1'), limiter.tryAcquire('u1'), limiter.tryAcquire('u1')]).toEqual([
      true,
      true,
      false,
    ]);
    now = 60_001;
    expect(limiter.tryAcquire('u1')).toBe(true);
  });
});
