import { AuthRateLimited, authThrottler, isAuthRateLimited } from './auth-rate-limit';

import type { ExecutionContext } from '@nestjs/common';

@AuthRateLimited()
class LimitedController {
  handle(): void {
    // Metadata carrier only.
  }
}

class OpenController {
  handle(): void {
    // Metadata carrier only.
  }

  @AuthRateLimited()
  limited(): void {
    // Metadata carrier only.
  }
}

/** A prototype method by name, without detaching it as `Class.prototype.method` would. */
function methodOf(target: { prototype: object }, name: string): () => void {
  return Object.getOwnPropertyDescriptor(target.prototype, name)?.value as () => void;
}

function contextOf(target: object, handler: () => void): ExecutionContext {
  return {
    getClass: () => target,
    getHandler: () => handler,
  } as unknown as ExecutionContext;
}

describe('auth rate limit', () => {
  it('applies to a marked controller or a marked route only', () => {
    expect(
      isAuthRateLimited(contextOf(LimitedController, methodOf(LimitedController, 'handle'))),
    ).toBe(true);
    expect(isAuthRateLimited(contextOf(OpenController, methodOf(OpenController, 'limited')))).toBe(
      true,
    );
    expect(isAuthRateLimited(contextOf(OpenController, methodOf(OpenController, 'handle')))).toBe(
      false,
    );
  });

  it('defines a one-minute "auth" throttler that skips unmarked routes', () => {
    const throttler = authThrottler(5);

    expect(throttler).toMatchObject({ name: 'auth', ttl: 60_000, limit: 5 });
    expect(throttler.skipIf?.(contextOf(OpenController, methodOf(OpenController, 'handle')))).toBe(
      true,
    );
    expect(
      throttler.skipIf?.(contextOf(LimitedController, methodOf(LimitedController, 'handle'))),
    ).toBe(false);
  });
});
