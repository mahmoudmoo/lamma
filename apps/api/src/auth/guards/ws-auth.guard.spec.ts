import { WsException } from '@nestjs/websockets';

import { WsAuthGuard } from './ws-auth.guard';

import type { ExecutionContext } from '@nestjs/common';

const NOW = 1_800_000_000_000;

function wsContext(data: object, type = 'ws') {
  const socket = { data, emit: jest.fn(), disconnect: jest.fn() };
  const context = {
    getType: () => type,
    switchToWs: () => ({ getClient: () => socket }),
  } as unknown as ExecutionContext;
  return { context, socket };
}

function messageOf(fn: () => unknown): unknown {
  try {
    fn();
  } catch (error) {
    expect(error).toBeInstanceOf(WsException);
    return (error as WsException).getError();
  }
  throw new Error('expected a WsException');
}

describe('WsAuthGuard', () => {
  const guard = new WsAuthGuard();

  beforeEach(() => {
    jest.useFakeTimers({ now: NOW });
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('allows a socket authenticated by the handshake whose token is still valid', () => {
    const { context } = wsContext({ userId: 'u1', authExpiresAt: NOW + 1 });

    expect(guard.canActivate(context)).toBe(true);
  });

  it('rejects a socket the handshake never authenticated', () => {
    const { context } = wsContext({});

    expect(messageOf(() => guard.canActivate(context))).toBe('UNAUTHORIZED');
  });

  it('expires the socket when its token has run out', () => {
    const { context, socket } = wsContext({ userId: 'u1', authExpiresAt: NOW });

    expect(messageOf(() => guard.canActivate(context))).toBe('AUTH_EXPIRED');
    expect(socket.emit).toHaveBeenCalledWith('auth:expired');
    expect(socket.disconnect).toHaveBeenCalledWith(true);
  });

  it('ignores non-socket contexts', () => {
    const { context } = wsContext({}, 'http');

    expect(guard.canActivate(context)).toBe(true);
  });
});
