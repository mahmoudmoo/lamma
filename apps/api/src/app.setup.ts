import helmet from 'helmet';
import { Logger } from 'nestjs-pino';

import { SocketAuthenticator } from './auth/ws/socket-auth';
import { createCorsOriginCheck } from './common/http/cors-origins';
import { requestIdMiddleware } from './common/middleware/request-id';
import { LammaIoAdapter } from './common/realtime/lamma-io.adapter';
import { AppConfigService } from './config/app-config.service';

import type { INestApplication } from '@nestjs/common';
import type { NestExpressApplication } from '@nestjs/platform-express';

/**
 * HTTP hardening, realtime and cross-cutting middleware, shared by `main.ts` and the integration
 * tests so both run the exact same stack.
 */
export function configureApp(app: INestApplication): void {
  const config = app.get(AppConfigService);

  // Per-IP rate limits need the real client IP, but only a known proxy may supply it (see
  // TRUST_PROXY_HOPS in env.schema.ts).
  const hops = config.get('TRUST_PROXY_HOPS');
  if (hops > 0) {
    (app as NestExpressApplication).set('trust proxy', hops);
  }

  app.useLogger(app.get(Logger));

  // Must run first: logs and error bodies read the id it assigns.
  app.use(requestIdMiddleware);
  // Secure default headers (CSP, HSTS, no sniffing, frame denial).
  app.use(helmet());

  // Threat: any website reading API responses from a player's browser. Only the configured
  // Flutter web origins are allowed; wildcard entries are limited to our own preview hostnames
  // (see cors-origins.ts).
  const isAllowedOrigin = createCorsOriginCheck(config.get('CORS_ORIGINS'));
  app.enableCors({
    origin: (origin: string | undefined, done: (err: Error | null, allow?: boolean) => void) => {
      done(null, isAllowedOrigin(origin));
    },
    credentials: true,
  });

  // Socket.IO for the realtime gateways, behind the same origin allow-list and the same access
  // tokens as REST (checked in every namespace's handshake).
  app.useWebSocketAdapter(
    new LammaIoAdapter(app, isAllowedOrigin, app.get(SocketAuthenticator).middleware),
  );

  // SIGTERM (Render deploys, Ctrl+C) runs shutdown hooks, e.g. closing sockets and the DB pool.
  app.enableShutdownHooks();
}
