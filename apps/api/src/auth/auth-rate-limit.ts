import { SetMetadata, type ExecutionContext } from '@nestjs/common';

import type { ThrottlerOptions } from '@nestjs/throttler';

export const AUTH_RATE_LIMITED_KEY = 'auth:rateLimited';
export const AUTH_THROTTLER = 'auth';
const ONE_MINUTE_MS = 60_000;

/**
 * Puts a controller (or route) under the strict auth budget on top of the global one.
 *
 * Threat: credential stuffing, password brute force and sign-up spam. Standards §10: 5/min/IP
 * (`AUTH_RATE_LIMIT_PER_MINUTE`), counted per route.
 */
export const AuthRateLimited = (): MethodDecorator & ClassDecorator =>
  SetMetadata(AUTH_RATE_LIMITED_KEY, true);

export function isAuthRateLimited(context: ExecutionContext): boolean {
  return [context.getHandler(), context.getClass()].some(
    (target) => Reflect.getMetadata(AUTH_RATE_LIMITED_KEY, target) === true,
  );
}

/**
 * The named `auth` throttler. It is registered globally but skips every route without
 * `@AuthRateLimited()`, so only the auth routes pay the strict budget.
 */
export function authThrottler(limitPerMinute: number): ThrottlerOptions {
  return {
    name: AUTH_THROTTLER,
    ttl: ONE_MINUTE_MS,
    limit: limitPerMinute,
    skipIf: (context) => !isAuthRateLimited(context),
  };
}
