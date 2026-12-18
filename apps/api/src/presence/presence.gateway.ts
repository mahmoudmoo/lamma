import {
  WebSocketGateway,
  type OnGatewayConnection,
  type OnGatewayDisconnect,
  type OnGatewayInit,
} from '@nestjs/websockets';

import { socketAuth } from '../auth/ws/socket-auth';
import { PresenceService } from './presence.service';

import type { Server, Socket } from 'socket.io';

/**
 * Presence over Socket.IO (LAM-52), main namespace `/`. The handshake already checked the access
 * token (LammaIoAdapter), so every connection here has a user id; a socket without one is
 * dropped. Clients send nothing on this namespace: they only listen for `presence:*` and
 * `friend:*` events on their own channel.
 */
@WebSocketGateway()
export class PresenceGateway
  implements OnGatewayInit<Server>, OnGatewayConnection<Socket>, OnGatewayDisconnect<Socket>
{
  constructor(private readonly presence: PresenceService) {}

  afterInit(server: Server): void {
    this.presence.attach(server.of('/'));
  }

  async handleConnection(socket: Socket): Promise<void> {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      socket.disconnect(true);
      return;
    }
    await this.presence.connected(socket, userId);
  }

  handleDisconnect(socket: Socket): void {
    const { userId } = socketAuth(socket);
    if (userId !== undefined) {
      this.presence.disconnected(userId);
    }
  }
}
