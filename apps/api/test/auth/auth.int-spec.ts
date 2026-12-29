import { Test } from '@nestjs/testing';
import { getOptionsToken } from '@nestjs/throttler';
import request from 'supertest';

import { ApiErrorSchema, AuthResponseSchema, MeSchema } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { authThrottler } from '../../src/auth/auth-rate-limit';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

const EMAIL = 'nour.s@lamma.example';
const PASSWORD = 'correct horse battery';

async function startApp(authLimit?: number): Promise<INestApplication<App>> {
  let builder = Test.createTestingModule({ imports: [AppModule] });
  if (authLimit !== undefined) {
    builder = builder.overrideProvider(getOptionsToken()).useValue({
      throttlers: [{ name: 'global', ttl: 60_000, limit: 1000 }, authThrottler(authLimit)],
    });
  }
  const moduleRef = await builder.compile();
  const app = moduleRef.createNestApplication<INestApplication<App>>();
  configureApp(app);
  await app.init();
  return app;
}

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

describe('Auth API (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    app = await startApp();
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  const register = (body: object = { email: EMAIL, password: PASSWORD }) =>
    http().post('/auth/register').send(body);

  describe('POST /auth/register', () => {
    it('201: creates the account with a hashed password and returns a session', async () => {
      const res = await register({ email: '  Nour.S@Lamma.Example ', password: PASSWORD }).expect(
        201,
      );

      const body = AuthResponseSchema.parse(res.body);
      expect(body.user).toMatchObject({
        email: EMAIL,
        username: null,
        displayName: 'nour.s',
        avatarUrl: null,
        needsOnboarding: true,
      });
      expect(JSON.stringify(res.body)).not.toContain('argon2');

      const row = await db.prisma.user.findUniqueOrThrow({ where: { email: EMAIL } });
      expect(row.passwordHash).toMatch(/^\$argon2id\$/);
      const tokens = await db.prisma.refreshToken.findMany({ where: { userId: row.id } });
      expect(tokens).toHaveLength(1);
      // Only the hash is stored, never the raw token.
      expect(tokens[0]?.tokenHash).not.toBe(body.refreshToken);
    });

    it('409 EMAIL_TAKEN for an existing email, whatever its case', async () => {
      await register().expect(201);

      const res = await register({ email: 'NOUR.S@lamma.example', password: PASSWORD }).expect(409);

      expect(errorCode(res.body)).toBe('EMAIL_TAKEN');
    });

    it.each([
      ['an invalid email', { email: 'nope', password: PASSWORD }],
      ['a 7-character password', { email: EMAIL, password: '1234567' }],
      ['a 73-character password', { email: EMAIL, password: 'x'.repeat(73) }],
      ['no body', undefined],
    ])('400 VALIDATION_ERROR for %s', async (_label, body) => {
      const res = await http().post('/auth/register').send(body).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });
  });

  describe('POST /auth/login', () => {
    beforeEach(async () => {
      await register().expect(201);
    });

    it('200: returns a new session for the right password', async () => {
      const res = await http()
        .post('/auth/login')
        .send({ email: 'Nour.S@lamma.example', password: PASSWORD })
        .expect(200);

      expect(AuthResponseSchema.parse(res.body).user.email).toBe(EMAIL);
    });

    it('401 INVALID_CREDENTIALS with the same message for a wrong password and an unknown email', async () => {
      const wrong = await http()
        .post('/auth/login')
        .send({ email: EMAIL, password: 'wrong password' })
        .expect(401);
      const unknown = await http()
        .post('/auth/login')
        .send({ email: 'ghost@lamma.example', password: PASSWORD })
        .expect(401);

      expect(errorCode(wrong.body)).toBe('INVALID_CREDENTIALS');
      expect(ApiErrorSchema.parse(unknown.body).error).toMatchObject({
        code: 'INVALID_CREDENTIALS',
        message: ApiErrorSchema.parse(wrong.body).error.message,
      });
    });

    it('401 for an account without a password (Google-only)', async () => {
      await createUser(db.prisma, { email: 'google@lamma.example', passwordHash: null });

      const res = await http()
        .post('/auth/login')
        .send({ email: 'google@lamma.example', password: PASSWORD })
        .expect(401);

      expect(errorCode(res.body)).toBe('INVALID_CREDENTIALS');
    });

    it('400 VALIDATION_ERROR for a malformed body', async () => {
      const res = await http().post('/auth/login').send({ email: EMAIL }).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });
  });

  describe('POST /auth/refresh', () => {
    it('200: rotates the refresh token and issues a working access token', async () => {
      const first = AuthResponseSchema.parse((await register().expect(201)).body);

      const res = await http()
        .post('/auth/refresh')
        .send({ refreshToken: first.refreshToken })
        .expect(200);

      const next = AuthResponseSchema.parse(res.body);
      expect(next.refreshToken).not.toBe(first.refreshToken);
      await http().get('/me').set('Authorization', `Bearer ${next.accessToken}`).expect(200);
    });

    it('401 on reuse of a rotated token, and the whole family is revoked', async () => {
      const first = AuthResponseSchema.parse((await register().expect(201)).body);
      const second = AuthResponseSchema.parse(
        (await http().post('/auth/refresh').send({ refreshToken: first.refreshToken }).expect(200))
          .body,
      );

      const reuse = await http()
        .post('/auth/refresh')
        .send({ refreshToken: first.refreshToken })
        .expect(401);
      expect(errorCode(reuse.body)).toBe('SESSION_EXPIRED');

      // The legitimate holder's newer token died with the family: both must sign in again.
      const after = await http()
        .post('/auth/refresh')
        .send({ refreshToken: second.refreshToken })
        .expect(401);
      expect(errorCode(after.body)).toBe('SESSION_EXPIRED');
      const live = await db.prisma.refreshToken.count({ where: { revokedAt: null } });
      expect(live).toBe(0);
    });

    it('keeps other sign-ins (families) alive when one is revoked', async () => {
      const deviceA = AuthResponseSchema.parse((await register().expect(201)).body);
      const deviceB = AuthResponseSchema.parse(
        (await http().post('/auth/login').send({ email: EMAIL, password: PASSWORD }).expect(200))
          .body,
      );
      await http().post('/auth/refresh').send({ refreshToken: deviceA.refreshToken }).expect(200);
      await http().post('/auth/refresh').send({ refreshToken: deviceA.refreshToken }).expect(401);

      await http().post('/auth/refresh').send({ refreshToken: deviceB.refreshToken }).expect(200);
    });

    it('401 for an unknown or expired token', async () => {
      const session = AuthResponseSchema.parse((await register().expect(201)).body);
      await db.prisma.refreshToken.updateMany({ data: { expiresAt: new Date(Date.now() - 1000) } });

      const expired = await http()
        .post('/auth/refresh')
        .send({ refreshToken: session.refreshToken })
        .expect(401);
      const unknown = await http()
        .post('/auth/refresh')
        .send({ refreshToken: 'never-issued' })
        .expect(401);

      expect(errorCode(expired.body)).toBe('SESSION_EXPIRED');
      expect(errorCode(unknown.body)).toBe('SESSION_EXPIRED');
    });

    it('400 without a refresh token', async () => {
      const res = await http().post('/auth/refresh').send({}).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });
  });

  describe('POST /auth/logout', () => {
    it('204 and the refresh token stops working', async () => {
      const session = AuthResponseSchema.parse((await register().expect(201)).body);

      await http().post('/auth/logout').send({ refreshToken: session.refreshToken }).expect(204);

      await http().post('/auth/refresh').send({ refreshToken: session.refreshToken }).expect(401);
    });

    it('204 for an unknown token (reveals nothing) and is idempotent', async () => {
      await http().post('/auth/logout').send({ refreshToken: 'never-issued' }).expect(204);
      await http().post('/auth/logout').send({ refreshToken: 'never-issued' }).expect(204);
    });

    it('400 without a refresh token', async () => {
      const res = await http().post('/auth/logout').send({}).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });
  });

  describe('GET /me', () => {
    it('200: the signed-in player, onboarding pending', async () => {
      const session = AuthResponseSchema.parse((await register().expect(201)).body);

      const res = await http()
        .get('/me')
        .set('Authorization', `Bearer ${session.accessToken}`)
        .expect(200);

      expect(MeSchema.parse(res.body)).toEqual(session.user);
    });

    it('200: needsOnboarding is false once a username is set', async () => {
      const user = await createUser(db.prisma, { username: 'nour.s', displayName: 'نور' });
      const token = app.get(TokenService).signAccessToken(user.id);

      const res = await http().get('/me').set('Authorization', `Bearer ${token}`).expect(200);

      expect(MeSchema.parse(res.body)).toMatchObject({
        username: 'nour.s',
        needsOnboarding: false,
      });
    });

    it.each([
      ['no token', undefined],
      ['a garbage token', 'Bearer garbage'],
    ])('401 UNAUTHORIZED with %s', async (_label, header) => {
      const req = http().get('/me');
      const res = await (header === undefined ? req : req.set('Authorization', header)).expect(401);

      expect(errorCode(res.body)).toBe('UNAUTHORIZED');
    });

    it('401 with an expired access token', async () => {
      const user = await createUser(db.prisma);
      const tokens = app.get(TokenService);
      jest.useFakeTimers({
        now: Date.now() - 16 * 60_000,
        doNotFake: ['nextTick', 'setImmediate'],
      });
      const stale = tokens.signAccessToken(user.id);
      jest.useRealTimers();

      const res = await http().get('/me').set('Authorization', `Bearer ${stale}`).expect(401);

      expect(errorCode(res.body)).toBe('UNAUTHORIZED');
    });

    it('401 when the account behind a valid token was deleted', async () => {
      const user = await createUser(db.prisma);
      const token = app.get(TokenService).signAccessToken(user.id);
      await db.prisma.user.delete({ where: { id: user.id } });

      await http().get('/me').set('Authorization', `Bearer ${token}`).expect(401);
    });
  });
});

describe('Auth rate limit (integration)', () => {
  useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    app = await startApp(5);
  });

  afterAll(async () => {
    await app.close();
  });

  it('answers 429 RATE_LIMITED after 5 attempts per minute from one IP', async () => {
    const server = app.getHttpServer();
    for (let i = 0; i < 5; i += 1) {
      await request(server)
        .post('/auth/login')
        .send({ email: EMAIL, password: 'wrong password' })
        .expect(401);
    }

    const res = await request(server)
      .post('/auth/login')
      .send({ email: EMAIL, password: PASSWORD })
      .expect(429);

    expect(errorCode(res.body)).toBe('RATE_LIMITED');
  });

  it('does not apply the auth budget to other routes', async () => {
    const server = app.getHttpServer();
    for (let i = 0; i < 7; i += 1) {
      await request(server).get('/health').expect(200);
    }
  });
});
