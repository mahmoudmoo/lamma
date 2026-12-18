import { randomUUID } from 'node:crypto';

import { UseGuards, type INestApplication } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Test } from '@nestjs/testing';
import {
  ConnectedSocket,
  SubscribeMessage,
  WebSocketGateway,
  WsException,
} from '@nestjs/websockets';
import { io, type Socket as ClientSocket } from 'socket.io-client';

import { AUTH_EXPIRED_EVENT } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { WsAuthGuard } from '../../src/auth/guards/ws-auth.guard';
import { TokenService } from '../../src/auth/token.service';
import { socketAuth } from '../../src/auth/ws/socket-auth';

import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { Socket } from 'socket.io';

const SECRET = 'test-secret-test-secret-test-secret-test';

/** Echoes the user id the handshake attached, so tests can see who the server thinks we are. */
@WebSocketGateway()
class WhoAmIGateway {
  @UseGuards(WsAuthGuard)
  @SubscribeMessage('whoami')
  whoami(@ConnectedSocket() socket: Socket): string {
    const { userId } = socketAuth(socket);
    if (userId === undefined) {
      throw new WsException('UNAUTHORIZED');
    }
    return userId;
  }
}

/** A gateway on its own namespace: the handshake check must cover it too. */
@WebSocketGateway({ namespace: '/game' })
class GameProbeGateway {}

/** A token signed like the API's, expiring at `exp` (epoch seconds). */
function tokenExpiringAt(userId: string, exp: number): string {
  return new JwtService().sign(
    { sub: userId, exp },
    { secret: SECRET, algorithm: 'HS256', issuer: 'lamma-api', audience: 'lamma-app' },
  );
}

describe('Socket.IO handshake auth (integration)', () => {
  let app: INestApplication;
  let url: string;
  const sockets: ClientSocket[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
      providers: [WhoAmIGateway, GameProbeGateway],
    }).compile();
    app = moduleRef.createNestApplication();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    url = `http://127.0.0.1:${port}`;
  });

  afterEach(() => {
    for (const socket of sockets.splice(0)) {
      socket.disconnect();
    }
  });

  afterAll(async () => {
    await app.close();
  });

  function open(auth?: object, namespace = ''): ClientSocket {
    const socket = io(`${url}${namespace}`, {
      transports: ['websocket'],
      reconnection: false,
      ...(auth === undefined ? {} : { auth }),
    });
    sockets.push(socket);
    return socket;
  }

  function outcome(socket: ClientSocket): Promise<string> {
    return new Promise((resolve) => {
      socket.on('connect', () => {
        resolve('connected');
      });
      socket.on('connect_error', (error) => {
        resolve(error.message);
      });
    });
  }

  it('accepts a valid access token and attaches the user id from it', async () => {
    const userId = randomUUID();
    const socket = open({ token: app.get(TokenService).signAccessToken(userId) });
    await expect(outcome(socket)).resolves.toBe('connected');

    await expect(socket.emitWithAck('whoami')).resolves.toBe(userId);
  });

  it('rejects a handshake without a token', async () => {
    await expect(outcome(open())).resolves.toBe('UNAUTHORIZED');
  });

  it('rejects a forged token', async () => {
    const forged = new JwtService().sign(
      { sub: randomUUID() },
      { secret: 'another-secret-another-secret-12345', expiresIn: 60 },
    );

    await expect(outcome(open({ token: forged }))).resolves.toBe('UNAUTHORIZED');
  });

  it('rejects an expired token with AUTH_EXPIRED', async () => {
    const expired = tokenExpiringAt(randomUUID(), Math.floor(Date.now() / 1000) - 60);

    await expect(outcome(open({ token: expired }))).resolves.toBe('AUTH_EXPIRED');
  });

  it('protects namespaces created by gateways too', async () => {
    await expect(outcome(open(undefined, '/game'))).resolves.toBe('UNAUTHORIZED');

    const token = app.get(TokenService).signAccessToken(randomUUID());
    await expect(outcome(open({ token }, '/game'))).resolves.toBe('connected');
  });

  it('emits auth:expired and disconnects when the token expires mid-session', async () => {
    // Expires at the next whole second: the connection is up first, then the timer fires.
    const exp = Math.floor(Date.now() / 1000) + 2;
    const socket = open({ token: tokenExpiringAt(randomUUID(), exp) });
    const expired = new Promise<void>((resolve) => {
      socket.on(AUTH_EXPIRED_EVENT, () => {
        resolve();
      });
    });
    const disconnected = new Promise<string>((resolve) => {
      socket.on('disconnect', (reason) => {
        resolve(reason);
      });
    });
    await expect(outcome(socket)).resolves.toBe('connected');

    await expired;
    await expect(disconnected).resolves.toBe('io server disconnect');
    expect(Date.now()).toBeGreaterThanOrEqual(exp * 1000);
  });
});
