import { IoAdapter } from '@nestjs/platform-socket.io';

import type { SocketMiddleware } from '../../auth/ws/socket-auth';
import type { INestApplicationContext } from '@nestjs/common';
import type { IncomingMessage } from 'node:http';
import type { Namespace, Server, ServerOptions } from 'socket.io';

type OriginCheck = (origin: string | undefined) => boolean;

/**
 * Socket.IO adapter for the gateways (presence, lobby, game, chat, stickers — added by later
 * issues). It applies the same origin allow-list as the REST API.
 *
 * Threat: cross-site WebSocket hijacking. Browsers do not apply CORS to the WebSocket upgrade, so a
 * malicious page could open a socket to the API from a player's browser. `cors` covers the HTTP
 * long-polling transport; `allowRequest` rejects the handshake itself (every transport) when a
 * browser sends a foreign `Origin`. Native clients send no `Origin` and are authenticated by
 * their token in the handshake: `authenticate` runs on every namespace, including the ones gateways
 * create later, so no gateway can be reached without a valid access token (Standards §10).
 */
export class LammaIoAdapter extends IoAdapter {
  constructor(
    app: INestApplicationContext,
    private readonly isAllowedOrigin: OriginCheck,
    private readonly authenticate: SocketMiddleware,
  ) {
    super(app);
  }

  override createIOServer(port: number | undefined, options?: ServerOptions): Server {
    const isAllowed = this.isAllowedOrigin;
    // Nest always passes its defaults (path, …); the spread keeps them and adds our checks.
    const merged = {
      ...options,
      cors: {
        origin: (
          origin: string | undefined,
          done: (err: Error | null, allow?: boolean) => void,
        ) => {
          done(null, isAllowed(origin));
        },
        credentials: true,
      },
      allowRequest: (req: IncomingMessage, done: (err: string | null, ok: boolean) => void) => {
        done(null, isAllowed(req.headers.origin));
      },
    } as ServerOptions;
    const server = super.createIOServer(port, merged);
    // The main namespace exists already; every namespace a gateway adds later gets it too.
    server.use(this.authenticate);
    server.on('new_namespace', (namespace: Namespace) => {
      namespace.use(this.authenticate);
    });
    return server;
  }
}
