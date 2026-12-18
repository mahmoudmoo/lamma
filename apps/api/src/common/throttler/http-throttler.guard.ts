import { type ExecutionContext, Injectable } from '@nestjs/common';
import { ThrottlerGuard } from '@nestjs/throttler';

/**
 * The global per-IP throttler, for HTTP only. Global guards also run on gateway handlers, where
 * `ThrottlerGuard` has no HTTP response to write its headers to and fails every event. Sockets get
 * their own per-socket limits with their features (Standards §10: chat 10/10 s, stickers 5/10 s,
 * game intents 5/s).
 */
@Injectable()
export class HttpThrottlerGuard extends ThrottlerGuard {
  protected override async shouldSkip(context: ExecutionContext): Promise<boolean> {
    return context.getType() !== 'http' || super.shouldSkip(context);
  }
}
