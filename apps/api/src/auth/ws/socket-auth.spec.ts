import { SocketAuthenticator, expireSocket, socketAuth } from './socket-auth';

import type { AccessTokenCheck, TokenService } from '../token.service';
import type { Socket } from 'socket.io';

const NOW = 1_800_000_000_000;

function fakeSocket(auth: unknown) {
  const listeners = new Map<string, () => void>();
  const socket = {
    handshake: { auth },
    data: {},
    emit: jest.fn(),
    disconnect: jest.fn(),
    once: jest.fn((event: string, listener: () => void) => {
      listeners.set(event, listener);
    }),
  };
  return { socket, asSocket: socket as unknown as Socket, listeners };
}

function setup(check: AccessTokenCheck) {
  const tokens = { checkAccessToken: jest.fn().mockReturnValue(check) };
  return { auth: new SocketAuthenticator(tokens as unknown as TokenService), tokens };
}

const VALID: AccessTokenCheck = {
  status: 'valid',
  token: { userId: 'u1', expiresAt: NOW + 60_000 },
};

describe('SocketAuthenticator', () => {
  beforeEach(() => {
    jest.useFakeTimers({ now: NOW });
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('accepts a valid token from handshake.auth and attaches the user id', () => {
    const { auth, tokens } = setup(VALID);
    const { asSocket } = fakeSocket({ token: 'a.b.c' });
    const next = jest.fn();

    auth.middleware(asSocket, next);

    expect(tokens.checkAccessToken).toHaveBeenCalledWith('a.b.c');
    expect(next).toHaveBeenCalledWith();
    expect(socketAuth(asSocket)).toEqual({ userId: 'u1', authExpiresAt: NOW + 60_000 });
  });

  it.each([[undefined], [{}], [{ token: '' }], [{ token: 42 }]])(
    'rejects a handshake without a usable token (%j) as UNAUTHORIZED',
    (handshakeAuth) => {
      const { auth, tokens } = setup({ status: 'invalid' });
      const { asSocket } = fakeSocket(handshakeAuth);
      const next = jest.fn();

      auth.middleware(asSocket, next);

      expect(tokens.checkAccessToken).toHaveBeenCalledWith(undefined);
      expect((next.mock.calls as [Error][])[0]?.[0].message).toBe('UNAUTHORIZED');
      expect(socketAuth(asSocket).userId).toBeUndefined();
    },
  );

  it('rejects an expired token as AUTH_EXPIRED so the client knows to refresh', () => {
    const { auth } = setup({ status: 'expired' });
    const { asSocket } = fakeSocket({ token: 'old' });
    const next = jest.fn();

    auth.middleware(asSocket, next);

    expect((next.mock.calls as [Error][])[0]?.[0].message).toBe('AUTH_EXPIRED');
  });

  it('emits auth:expired and disconnects when the token expires mid-session', () => {
    const { auth } = setup(VALID);
    const { socket, asSocket } = fakeSocket({ token: 'a.b.c' });
    auth.middleware(asSocket, jest.fn());

    jest.advanceTimersByTime(59_999);
    expect(socket.emit).not.toHaveBeenCalled();

    jest.advanceTimersByTime(1);
    expect(socket.emit).toHaveBeenCalledWith('auth:expired');
    expect(socket.disconnect).toHaveBeenCalledWith(true);
  });

  it('cancels the expiry timer when the socket disconnects first', () => {
    const { auth } = setup(VALID);
    const { socket, asSocket, listeners } = fakeSocket({ token: 'a.b.c' });
    auth.middleware(asSocket, jest.fn());

    listeners.get('disconnect')?.();
    jest.advanceTimersByTime(120_000);

    expect(socket.emit).not.toHaveBeenCalled();
  });
});

describe('expireSocket', () => {
  it('tells the client before closing the connection', () => {
    const { socket, asSocket } = fakeSocket({});

    expireSocket(asSocket);

    expect(socket.emit).toHaveBeenCalledWith('auth:expired');
    expect(socket.disconnect).toHaveBeenCalledWith(true);
    expect(socket.emit.mock.invocationCallOrder[0]).toBeLessThan(
      socket.disconnect.mock.invocationCallOrder[0] ?? 0,
    );
  });
});
