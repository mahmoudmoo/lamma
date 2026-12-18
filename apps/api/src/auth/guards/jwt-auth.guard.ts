import {
  type CanActivate,
  type ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';

import { ErrorCode } from '@lamma/shared';

import { IS_PUBLIC_KEY } from '../decorators/public.decorator';
import { TokenService } from '../token.service';

import type { AuthenticatedRequest } from '../principal';
import type { Request } from 'express';

/** The token of an `Authorization: Bearer <token>` header, if well-formed. */
export function bearerToken(req: Request): string | undefined {
  const match = /^Bearer ([\w.~+/=-]+)$/i.exec(req.get('authorization') ?? '');
  return match?.[1];
}

/**
 * Global guard: every HTTP route needs a valid access token unless marked `@Public()`, so a new
 * route that forgets a decorator fails closed (401) instead of exposing player data.
 *
 * The token comes from `Authorization: Bearer` only — never a cookie (no CSRF surface) and never a
 * query string (it would leak through logs, history and referrers). Sockets are authenticated in
 * the handshake instead (see `SocketAuthenticator`), so non-HTTP contexts are left to `WsAuthGuard`.
 *
 * @throws UnauthorizedException (401 `UNAUTHORIZED`) when the token is missing, malformed,
 * expired or forged. One generic error for all cases: the client only needs to know to refresh.
 */
@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly tokens: TokenService,
  ) {}

  canActivate(context: ExecutionContext): boolean {
    if (context.getType() !== 'http') {
      return true;
    }
    const isPublic = this.reflector.getAllAndOverride<boolean | undefined>(IS_PUBLIC_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);
    if (isPublic === true) {
      return true;
    }

    const req = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const principal = this.tokens.verifyAccessToken(bearerToken(req));
    if (!principal) {
      throw new UnauthorizedException({
        code: ErrorCode.UNAUTHORIZED,
        message: 'Authentication required',
      });
    }
    req.principal = principal;
    return true;
  }
}
