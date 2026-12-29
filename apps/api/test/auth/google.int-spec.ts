import { type INestApplication, Logger } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getOptionsToken } from '@nestjs/throttler';
import request from 'supertest';

import { ApiErrorSchema, AuthResponseSchema, MeSchema } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { authThrottler } from '../../src/auth/auth-rate-limit';
import {
  FakeGoogleTokenVerifier,
  fakeGoogleToken,
  type FakeGoogleClaims,
} from '../../src/auth/google/fake-google-token.verifier';
import {
  GoogleSignInDisabledError,
  GoogleTokenVerifier,
} from '../../src/auth/google/google-token-verifier';
import { PasswordHasher } from '../../src/auth/password-hasher';
import { useTestDatabase } from '../db';
import { createAuthIdentity, createUser } from '../factories';

import type { App } from 'supertest/types';

const PASSWORD = 'correct horse battery';

const nour: FakeGoogleClaims = {
  sub: 'google-sub-nour',
  email: 'nour.hassan@gmail.example',
  email_verified: true,
  name: 'Nour Hassan',
};

/**
 * `POST /auth/google` end to end through the real app, database and guards. Only Google itself is
 * replaced (Standards §7: no real Google sign-in in tests): the `GoogleTokenVerifier` provider is
 * overridden with the deterministic fake.
 */
async function startApp(
  verifier: GoogleTokenVerifier | null,
  authLimit = 1000,
): Promise<INestApplication<App>> {
  let builder = Test.createTestingModule({ imports: [AppModule] })
    .overrideProvider(getOptionsToken())
    .useValue({
      throttlers: [{ name: 'global', ttl: 60_000, limit: 1000 }, authThrottler(authLimit)],
    });
  if (verifier) {
    builder = builder.overrideProvider(GoogleTokenVerifier).useValue(verifier);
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

describe('POST /auth/google (integration)', () => {
  const db = useTestDatabase(() => app);
  const verifier = new FakeGoogleTokenVerifier();
  let app: INestApplication<App>;

  const google = (body: object) => request(app.getHttpServer()).post('/auth/google').send(body);

  beforeAll(async () => {
    jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    app = await startApp(verifier);
  });

  afterAll(async () => {
    await app.close();
    jest.restoreAllMocks();
  });

  describe('a new Google account', () => {
    it('200: creates a password-less player who needs onboarding, and links the identity', async () => {
      const res = await google({ idToken: fakeGoogleToken(nour) }).expect(200);

      const body = AuthResponseSchema.parse(res.body);
      expect(body.user).toMatchObject({
        email: nour.email,
        username: null,
        displayName: 'Nour Hassan',
        needsOnboarding: true,
      });

      const row = await db.prisma.user.findUniqueOrThrow({
        where: { email: nour.email },
        include: { identities: true },
      });
      expect(row.passwordHash).toBeNull();
      expect(row.identities).toEqual([
        expect.objectContaining({ provider: 'google', subject: nour.sub }),
      ]);
      expect(await db.prisma.refreshToken.count({ where: { userId: row.id } })).toBe(1);
    });

    it('the access token works for GET /me', async () => {
      const { accessToken } = AuthResponseSchema.parse(
        (await google({ idToken: fakeGoogleToken(nour) }).expect(200)).body,
      );

      const me = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${accessToken}`)
        .expect(200);
      expect(MeSchema.parse(me.body).email).toBe(nour.email);
    });

    it('never takes the email or name from the body', async () => {
      const res = await google({
        idToken: fakeGoogleToken(nour),
        email: 'boss@lamma.example',
        displayName: 'Boss',
      }).expect(200);

      expect(res.body).toMatchObject({ user: { email: nour.email, displayName: 'Nour Hassan' } });
      expect(await db.prisma.user.count({ where: { email: 'boss@lamma.example' } })).toBe(0);
    });
  });

  describe('a returning Google account', () => {
    it('signs into the same account (no duplicate rows) and skips onboarding once named', async () => {
      const first = AuthResponseSchema.parse(
        (await google({ idToken: fakeGoogleToken(nour) }).expect(200)).body,
      );
      await db.prisma.user.update({ where: { id: first.user.id }, data: { username: 'nour' } });

      const second = AuthResponseSchema.parse(
        (await google({ idToken: fakeGoogleToken({ ...nour, name: 'Renamed' }) }).expect(200)).body,
      );

      expect(second.user).toMatchObject({ id: first.user.id, needsOnboarding: false });
      expect(await db.prisma.user.count()).toBe(1);
      expect(await db.prisma.authIdentity.count()).toBe(1);
    });

    it('finds the account by `sub`, even when the Google email changed', async () => {
      const player = await createUser(db.prisma, { email: 'old@gmail.example' });
      await createAuthIdentity(db.prisma, player.id, { subject: 'stable-sub' });

      const res = await google({
        idToken: fakeGoogleToken({ ...nour, sub: 'stable-sub', email: 'new@gmail.example' }),
      }).expect(200);

      expect(res.body).toMatchObject({ user: { id: player.id, email: 'old@gmail.example' } });
    });
  });

  describe('account linking', () => {
    it('links Google to an existing email account and ends what the unproven password could do (LAM-67)', async () => {
      // Lamma never checked that whoever chose this password owns the address; Google just did.
      // Someone could have registered the address first to wait for its owner (pre-hijacking).
      const existing = await createUser(db.prisma, {
        email: nour.email,
        passwordHash: await new PasswordHasher().hash(PASSWORD),
      });
      const before = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: nour.email, password: PASSWORD })
        .expect(200);
      const { refreshToken } = AuthResponseSchema.parse(before.body);

      const res = await google({ idToken: fakeGoogleToken(nour) }).expect(200);

      expect(AuthResponseSchema.parse(res.body).user).toMatchObject({
        id: existing.id,
        username: existing.username,
        needsOnboarding: false,
      });
      await expect(
        db.prisma.authIdentity.findFirstOrThrow({ where: { userId: existing.id } }),
      ).resolves.toMatchObject({ subject: nour.sub });
      const login = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: nour.email, password: PASSWORD })
        .expect(401);
      expect(errorCode(login.body)).toBe('INVALID_CREDENTIALS');
      await request(app.getHttpServer()).post('/auth/refresh').send({ refreshToken }).expect(401);
      // The session Google just started keeps working.
      await request(app.getHttpServer())
        .post('/auth/refresh')
        .send({ refreshToken: AuthResponseSchema.parse(res.body).refreshToken })
        .expect(200);
    });

    it('409 GOOGLE_ACCOUNT_CONFLICT and nothing linked when the email has another Google account', async () => {
      const existing = await createUser(db.prisma, { email: nour.email });
      await createAuthIdentity(db.prisma, existing.id, { subject: 'previous-owner-sub' });

      const res = await google({ idToken: fakeGoogleToken(nour) }).expect(409);

      expect(errorCode(res.body)).toBe('GOOGLE_ACCOUNT_CONFLICT');
      expect(await db.prisma.authIdentity.count()).toBe(1);
    });

    it('password login for a Google-only account is the generic INVALID_CREDENTIALS', async () => {
      await google({ idToken: fakeGoogleToken(nour) }).expect(200);

      const res = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: nour.email, password: PASSWORD })
        .expect(401);

      expect(errorCode(res.body)).toBe('INVALID_CREDENTIALS');
    });
  });

  describe('errors', () => {
    it('401 GOOGLE_TOKEN_INVALID for a token that fails verification', async () => {
      const res = await google({ idToken: 'header.forged-payload.signature' }).expect(401);

      expect(errorCode(res.body)).toBe('GOOGLE_TOKEN_INVALID');
      expect(await db.prisma.user.count()).toBe(0);
    });

    it('403 GOOGLE_EMAIL_UNVERIFIED, and no account is created or linked', async () => {
      await createUser(db.prisma, { email: nour.email });

      const res = await google({
        idToken: fakeGoogleToken({ ...nour, email_verified: false }),
      }).expect(403);

      expect(errorCode(res.body)).toBe('GOOGLE_EMAIL_UNVERIFIED');
      expect(await db.prisma.authIdentity.count()).toBe(0);
    });

    it('400 VALIDATION_ERROR without an idToken', async () => {
      const res = await google({}).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });

    it('503 GOOGLE_SIGN_IN_DISABLED when the verifier reports no client ids', async () => {
      jest.spyOn(verifier, 'verify').mockRejectedValueOnce(new GoogleSignInDisabledError());

      const res = await google({ idToken: fakeGoogleToken(nour) }).expect(503);

      expect(errorCode(res.body)).toBe('GOOGLE_SIGN_IN_DISABLED');
    });
  });
});

describe('POST /auth/google rate limit (integration)', () => {
  useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    app = await startApp(new FakeGoogleTokenVerifier(), 5);
  });

  afterAll(async () => {
    await app.close();
  });

  it('is limited like login: 429 RATE_LIMITED after 5 attempts per minute from one IP', async () => {
    const server = app.getHttpServer();
    for (let attempt = 0; attempt < 5; attempt += 1) {
      await request(server).post('/auth/google').send({ idToken: 'bad' }).expect(401);
    }
    const res = await request(server).post('/auth/google').send({ idToken: 'bad' }).expect(429);

    expect(errorCode(res.body)).toBe('RATE_LIMITED');
  });
});

describe('POST /auth/google without GOOGLE_CLIENT_IDS (integration)', () => {
  useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    // The real verifier with the test env, which sets no client ids: like a deploy before the
    // Google console is configured. The API must still boot and answer cleanly.
    app = await startApp(null);
  });

  afterAll(async () => {
    await app.close();
  });

  it('boots, stays healthy and answers 503 GOOGLE_SIGN_IN_DISABLED without calling Google', async () => {
    const server = app.getHttpServer();
    await request(server).get('/health').expect(200);

    const res = await request(server)
      .post('/auth/google')
      .send({ idToken: fakeGoogleToken(nour) })
      .expect(503);

    expect(errorCode(res.body)).toBe('GOOGLE_SIGN_IN_DISABLED');
  });
});
