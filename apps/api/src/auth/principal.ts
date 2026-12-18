import type { Request } from 'express';

/**
 * Who a request or socket acts for, taken from the verified access token. `userId` is the only
 * source of identity (Standards §10) — never the body, query, path or an event payload.
 */
export interface AuthPrincipal {
  userId: string;
}

/** A request after `JwtAuthGuard` accepted it. */
export interface AuthenticatedRequest extends Request {
  principal?: AuthPrincipal;
}
