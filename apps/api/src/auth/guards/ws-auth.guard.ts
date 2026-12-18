import { type CanActivate, type ExecutionContext, Injectable } from '@nestjs/common';
import { WsException } from '@nestjs/websockets';

import { SocketAuthError } from '@lamma/shared';

import { expireSocket, socketAuth } from '../ws/socket-auth';

import type { Socket } from 'socket.io';

/**
 * Guard for gateway handlers (`@UseGuards(WsAuthGuard)`). The handshake already rejected
 * unauthenticated sockets; this is defence in depth for every event:
 *
 * - no `userId` on the socket (e.g. a gateway reached without the handshake middleware) → reject;
 * - the handshake token has expired (the expiry timer may not have fired yet, e.g. under load) →
 *   emit `auth:expired`, disconnect and reject, so no intent is ever processed on a dead token.
 */
@Injectable()
export class WsAuthGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    if (context.getType() !== 'ws') {
      return true;
    }
    const socket = context.switchToWs().getClient<Socket>();
    const { userId, authExpiresAt } = socketAuth(socket);
    if (userId === undefined || authExpiresAt === undefined) {
      throw new WsException(SocketAuthError.UNAUTHORIZED);
    }
    if (authExpiresAt <= Date.now()) {
      expireSocket(socket);
      throw new WsException(SocketAuthError.AUTH_EXPIRED);
    }
    return true;
  }
}
