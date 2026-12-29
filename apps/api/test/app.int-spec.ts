import { Test } from '@nestjs/testing';
import { getOptionsToken } from '@nestjs/throttler';
import { WebSocketGateway } from '@nestjs/websockets';
import { io, type Socket } from 'socket.io-client';
import request from 'supertest';

import { ApiErrorSchema, HealthResponseSchema, SUPPORTED_GAMES_HEADER } from '@lamma/shared';

import { AppModule } from '../src/app.module';
import { configureApp } from '../src/app.setup';
import { TokenService } from '../src/auth/token.service';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

const ALLOWED_ORIGIN = 'http://localhost:5173';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/** No gateways exist yet (they arrive with their features); this one makes Nest start Socket.IO. */
@WebSocketGateway()
class ProbeGateway {}

async function startApp(rateLimit?: number): Promise<INestApplication<App>> {
  let builder = Test.createTestingModule({ imports: [AppModule], providers: [ProbeGateway] });
  if (rateLimit !== undefined) {
    builder = builder
      .overrideProvider(getOptionsToken())
      .useValue({ throttlers: [{ name: 'global', ttl: 60_000, limit: rateLimit }] });
  }
  const moduleRef = await builder.compile();
  const app = moduleRef.createNestApplication<INestApplication<App>>();
  configureApp(app);
  await app.listen(0);
  return app;
}

describe('API bootstrap (integration)', () => {
  let app: INestApplication<App>;

  beforeAll(async () => {
    app = await startApp();
  });

  afterAll(async () => {
    await app.close();
  });

  describe('GET /health', () => {
    it('reports liveness and the build version', async () => {
      const res = await request(app.getHttpServer()).get('/health').expect(200);

      expect(HealthResponseSchema.parse(res.body)).toEqual({ status: 'ok', version: 'test-sha' });
    });

    it('tags the response with a request id and hardened headers', async () => {
      const res = await request(app.getHttpServer()).get('/health').expect(200);

      expect(res.headers['x-request-id']).toMatch(UUID);
      expect(res.headers['x-content-type-options']).toBe('nosniff');
      expect(res.headers['x-powered-by']).toBeUndefined();
    });

    it('reuses a well-formed incoming request id', async () => {
      const id = '0b8f5a52-4c1e-4d3e-9a51-2f6b5c7d8e9f';
      const res = await request(app.getHttpServer()).get('/health').set('x-request-id', id);

      expect(res.headers['x-request-id']).toBe(id);
    });
  });

  it('answers an unknown route with the error envelope', async () => {
    const res = await request(app.getHttpServer()).get('/nope').expect(404);

    const { error } = ApiErrorSchema.parse(res.body);
    expect(error.code).toBe('NOT_FOUND');
    expect(error.requestId).toBe(res.headers['x-request-id']);
  });

  describe('CORS', () => {
    it('allows the configured origin', async () => {
      const res = await request(app.getHttpServer()).get('/health').set('Origin', ALLOWED_ORIGIN);

      expect(res.headers['access-control-allow-origin']).toBe(ALLOWED_ORIGIN);
      expect(res.headers['access-control-allow-credentials']).toBe('true');
    });

    it('lets the web app say which games it can show (LAM-74)', async () => {
      const res = await request(app.getHttpServer())
        .options('/rooms')
        .set('Origin', ALLOWED_ORIGIN)
        .set('Access-Control-Request-Method', 'POST')
        .set('Access-Control-Request-Headers', `authorization,${SUPPORTED_GAMES_HEADER}`);

      expect(res.headers['access-control-allow-headers']).toContain(SUPPORTED_GAMES_HEADER);
    });

    it('does not grant a foreign origin', async () => {
      const res = await request(app.getHttpServer())
        .get('/health')
        .set('Origin', 'https://evil.example');

      expect(res.headers['access-control-allow-origin']).toBeUndefined();
    });
  });

  describe('Socket.IO adapter', () => {
    const sockets: Socket[] = [];

    afterEach(() => {
      for (const socket of sockets.splice(0)) {
        socket.disconnect();
      }
    });

    function connect(origin?: string): Promise<'connected' | 'rejected'> {
      const { port } = (app.getHttpServer() as unknown as Server).address() as AddressInfo;
      // A valid token, so only the origin decides here (handshake auth: test/auth/).
      const token = app.get(TokenService).signAccessToken('0b8f5a52-4c1e-4d3e-9a51-2f6b5c7d8e9f');
      const socket = io(`http://127.0.0.1:${port}`, {
        transports: ['websocket'],
        reconnection: false,
        auth: { token },
        ...(origin === undefined ? {} : { extraHeaders: { origin } }),
      });
      sockets.push(socket);
      return new Promise((resolve) => {
        socket.on('connect', () => {
          resolve('connected');
        });
        socket.on('connect_error', () => {
          resolve('rejected');
        });
      });
    }

    it('accepts the allowed browser origin', async () => {
      await expect(connect(ALLOWED_ORIGIN)).resolves.toBe('connected');
    });

    it('accepts native clients, which send no Origin', async () => {
      await expect(connect()).resolves.toBe('connected');
    });

    it('rejects a handshake from a foreign origin (cross-site WebSocket hijacking)', async () => {
      await expect(connect('https://evil.example')).resolves.toBe('rejected');
    });
  });
});

describe('rate limiting (integration)', () => {
  let app: INestApplication<App>;

  beforeAll(async () => {
    app = await startApp(2);
  });

  afterAll(async () => {
    await app.close();
  });

  it('answers 429 RATE_LIMITED once the per-IP budget is spent', async () => {
    const server = app.getHttpServer();
    await request(server).get('/health').expect(200);
    await request(server).get('/health').expect(200);
    const res = await request(server).get('/health').expect(429);

    expect(ApiErrorSchema.parse(res.body).error.code).toBe('RATE_LIMITED');
  });
});
