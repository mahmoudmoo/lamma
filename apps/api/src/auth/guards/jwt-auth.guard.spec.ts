import { UnauthorizedException, type ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';

import { JwtAuthGuard } from './jwt-auth.guard';

import type { AuthenticatedRequest } from '../principal';
import type { TokenService } from '../token.service';

function httpContext(req: Partial<AuthenticatedRequest>, type = 'http'): ExecutionContext {
  return {
    getType: () => type,
    getHandler: () => undefined,
    getClass: () => undefined,
    switchToHttp: () => ({ getRequest: () => req }),
  } as unknown as ExecutionContext;
}

function requestWith(authorization?: string): Partial<AuthenticatedRequest> {
  return {
    get: ((name: string) =>
      name.toLowerCase() === 'authorization'
        ? authorization
        : undefined) as AuthenticatedRequest['get'],
  };
}

function setup(isPublic?: boolean) {
  const reflector = { getAllAndOverride: jest.fn().mockReturnValue(isPublic) };
  const tokens = {
    verifyAccessToken: jest.fn((token?: string) => (token === 'good' ? { userId: 'u1' } : null)),
  };
  const guard = new JwtAuthGuard(
    reflector as unknown as Reflector,
    tokens as unknown as TokenService,
  );
  return { guard, tokens };
}

function codeOf(fn: () => unknown): unknown {
  try {
    fn();
  } catch (error) {
    expect(error).toBeInstanceOf(UnauthorizedException);
    return ((error as UnauthorizedException).getResponse() as { code: string }).code;
  }
  throw new Error('expected a 401');
}

describe('JwtAuthGuard', () => {
  it('lets @Public() routes through without a token', () => {
    const { guard, tokens } = setup(true);

    expect(guard.canActivate(httpContext(requestWith()))).toBe(true);
    expect(tokens.verifyAccessToken).not.toHaveBeenCalled();
  });

  it('attaches the principal of a valid bearer token', () => {
    const { guard } = setup();
    const req = requestWith('Bearer good');

    expect(guard.canActivate(httpContext(req))).toBe(true);
    expect(req.principal).toEqual({ userId: 'u1' });
  });

  it.each([
    ['no header', undefined],
    ['an invalid token', 'Bearer bad'],
    ['another scheme', 'Basic good'],
    ['a malformed header', 'Bearer good extra'],
  ])('answers 401 UNAUTHORIZED for %s', (_label, header) => {
    const { guard } = setup();

    expect(codeOf(() => guard.canActivate(httpContext(requestWith(header))))).toBe('UNAUTHORIZED');
  });

  it('leaves socket handlers to the handshake and WsAuthGuard', () => {
    const { guard, tokens } = setup();

    expect(guard.canActivate(httpContext(requestWith(), 'ws'))).toBe(true);
    expect(tokens.verifyAccessToken).not.toHaveBeenCalled();
  });

  it('reads the public flag from the handler and the class', () => {
    const reflector = new Reflector();
    const spy = jest.spyOn(reflector, 'getAllAndOverride').mockReturnValue(true);
    const guard = new JwtAuthGuard(reflector, {} as unknown as TokenService);

    guard.canActivate(httpContext(requestWith()));

    expect(spy).toHaveBeenCalledWith('auth:isPublic', [undefined, undefined]);
  });
});
