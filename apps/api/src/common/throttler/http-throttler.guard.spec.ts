import { ThrottlerGuard } from '@nestjs/throttler';

import { HttpThrottlerGuard } from './http-throttler.guard';

import type { ExecutionContext } from '@nestjs/common';

class TestableGuard extends HttpThrottlerGuard {
  skip(context: ExecutionContext): Promise<boolean> {
    return this.shouldSkip(context);
  }
}

function contextOf(type: string): ExecutionContext {
  return { getType: () => type } as unknown as ExecutionContext;
}

describe('HttpThrottlerGuard', () => {
  const guard = Object.create(TestableGuard.prototype) as TestableGuard;

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('skips socket handlers', async () => {
    const parent = jest.spyOn(ThrottlerGuard.prototype as never, 'shouldSkip');

    await expect(guard.skip(contextOf('ws'))).resolves.toBe(true);
    expect(parent).not.toHaveBeenCalled();
  });

  it('defers to the default rules for HTTP routes', async () => {
    jest
      .spyOn(
        ThrottlerGuard.prototype as unknown as { shouldSkip: () => Promise<boolean> },
        'shouldSkip',
      )
      .mockResolvedValue(false);

    await expect(guard.skip(contextOf('http'))).resolves.toBe(false);
  });
});
