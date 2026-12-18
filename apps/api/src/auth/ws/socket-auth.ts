import { Injectable } from '@nestjs/common';

import { AUTH_EXPIRED_EVENT, SocketAuthError, SocketAuthSchema } from '@lamma/shared';

import { TokenService } from '../token.service';

import type { Socket } from 'socket.io';

/** What the handshake attaches to `socket.data` once the access token checked out. */
export interface SocketAuthData {
  userId: string;
  /** Expiry of the handshake's access token, epoch milliseconds. */
  authExpiresAt: number;
}

/** Socket.IO middleware signature (`server.use` / `namespace.use`). */
export type SocketMiddleware = (socket: Socket, next: (err?: Error) => void) => void;

/** The auth data of a socket; empty until the handshake middleware accepted it. */
export function socketAuth(socket: Socket): Partial<SocketAuthData> {
  return socket.data as Partial<SocketAuthData>;
}

/**
 * Tells the client its access token expired, then drops the connection. The client refreshes
 * its tokens and reconnects with the new access token (which passes the handshake again).
 */
export function expireSocket(socket: Socket): void {
  socket.emit(AUTH_EXPIRED_EVENT);
  // `true` closes the underlying connection: the token is dead for every namespace.
  socket.disconnect(true);
}

/**
 * Authenticates every Socket.IO connection in its handshake (all namespaces, see
 * `LammaIoAdapter`), with the same access tokens as the REST API.
 *
 * - The token is read from `handshake.auth.token` only — never the query string, which ends up in
 *   proxy and server logs.
 * - Missing/invalid → `connect_error` `UNAUTHORIZED`; expired → `AUTH_EXPIRED` (refresh, retry).
 * - The user id is attached to `socket.data.userId`; handlers take identity from there, never from
 *   an event payload (Standards §10).
 * - Threat: a long-lived socket outliving its token, i.e. a revoked session that keeps playing. A
 *   timer fires at the token's expiry, emits `auth:expired` and disconnects.
 */
@Injectable()
export class SocketAuthenticator {
  constructor(private readonly tokens: TokenService) {}

  readonly middleware: SocketMiddleware = (socket, next) => {
    const auth = SocketAuthSchema.safeParse(socket.handshake.auth);
    const check = this.tokens.checkAccessToken(auth.success ? auth.data.token : undefined);
    if (check.status !== 'valid') {
      next(
        new Error(
          check.status === 'expired' ? SocketAuthError.AUTH_EXPIRED : SocketAuthError.UNAUTHORIZED,
        ),
      );
      return;
    }
    const data = socketAuth(socket);
    data.userId = check.token.userId;
    data.authExpiresAt = check.token.expiresAt;
    this.scheduleExpiry(socket, check.token.expiresAt);
    next();
  };

  private scheduleExpiry(socket: Socket, expiresAt: number): void {
    const timer = setTimeout(
      () => {
        expireSocket(socket);
      },
      Math.max(expiresAt - Date.now(), 0),
    );
    // A pending expiry must not keep the process alive on shutdown.
    timer.unref();
    socket.once('disconnect', () => {
      clearTimeout(timer);
    });
  }
}
