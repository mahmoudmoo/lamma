import { Test } from '@nestjs/testing';
import request from 'supertest';

import { ApiErrorSchema, MeSchema, UsernameAvailabilitySchema } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

const DAY_MS = 86_400_000;

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

describe('Profile API (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  /** A signed-in player; `username: null` is a fresh sign-up that still has to onboard. */
  async function player(overrides: { username?: string | null } = {}) {
    const user = await createUser(db.prisma, { username: null, ...overrides });
    const auth = `Bearer ${app.get(TokenService).signAccessToken(user.id)}`;
    return { user, auth };
  }

  describe('GET /users/username-available', () => {
    it('200: a free name is available (case and spaces normalized)', async () => {
      const { auth } = await player();

      const res = await http()
        .get('/users/username-available')
        .query({ u: ' Free_Name ' })
        .set('Authorization', auth)
        .expect(200);

      expect(UsernameAvailabilitySchema.parse(res.body)).toEqual({ available: true });
    });

    it('200 TAKEN: case-insensitively, but never against yourself', async () => {
      await createUser(db.prisma, { username: 'nour.s' });
      const me = await player({ username: 'mine_1' });

      const taken = await http()
        .get('/users/username-available')
        .query({ u: 'NOUR.S' })
        .set('Authorization', me.auth)
        .expect(200);
      const own = await http()
        .get('/users/username-available')
        .query({ u: 'mine_1' })
        .set('Authorization', me.auth)
        .expect(200);

      expect(taken.body).toEqual({ available: false, reason: 'TAKEN' });
      expect(own.body).toEqual({ available: true });
    });

    it.each([
      ['admin', 'RESERVED'],
      ['ab', 'INVALID'],
      ['has space', 'INVALID'],
      ['x'.repeat(30), 'INVALID'],
    ])('200 for %j: %s', async (u, reason) => {
      const { auth } = await player();

      const res = await http()
        .get('/users/username-available')
        .query({ u })
        .set('Authorization', auth)
        .expect(200);

      expect(res.body).toEqual({ available: false, reason });
    });

    it('400 VALIDATION_ERROR without the u parameter', async () => {
      const { auth } = await player();

      const res = await http()
        .get('/users/username-available')
        .set('Authorization', auth)
        .expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });

    it('401 without a token', async () => {
      const res = await http().get('/users/username-available').query({ u: 'nour' }).expect(401);

      expect(errorCode(res.body)).toBe('UNAUTHORIZED');
    });
  });

  describe('PUT /me/profile', () => {
    it('200: onboarding sets the username and display name', async () => {
      const { user, auth } = await player();

      const res = await http()
        .put('/me/profile')
        .set('Authorization', auth)
        .send({ username: ' Mahmoud_10 ', displayName: ' محمود ' })
        .expect(200);

      expect(MeSchema.parse(res.body)).toMatchObject({
        id: user.id,
        username: 'mahmoud_10',
        displayName: 'محمود',
        needsOnboarding: false,
      });
      const row = await db.prisma.user.findUniqueOrThrow({ where: { id: user.id } });
      expect(row.username).toBe('mahmoud_10');
      // The first pick is free: it does not start the 30-day cooldown.
      expect(row.usernameChangedAt).toBeNull();
      expect(JSON.stringify(res.body)).not.toContain('passwordHash');
    });

    it('409 USERNAME_TAKEN, whatever the case, and the account stays unchanged', async () => {
      await createUser(db.prisma, { username: 'taken.one' });
      const { user, auth } = await player();

      const res = await http()
        .put('/me/profile')
        .set('Authorization', auth)
        .send({ username: 'Taken.One', displayName: 'x' })
        .expect(409);

      expect(errorCode(res.body)).toBe('USERNAME_TAKEN');
      const row = await db.prisma.user.findUniqueOrThrow({ where: { id: user.id } });
      expect(row.username).toBeNull();
    });

    it('409 for exactly one of two simultaneous claims', async () => {
      const a = await player();
      const b = await player();

      const results = await Promise.all(
        [a, b].map(({ auth }) =>
          http()
            .put('/me/profile')
            .set('Authorization', auth)
            .send({ username: 'race_name', displayName: 'x' }),
        ),
      );

      expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
    });

    it.each([
      ['a reserved name', { username: 'admin', displayName: 'x' }],
      ['a too short name', { username: 'ab', displayName: 'x' }],
      ['illegal characters', { username: 'no spaces', displayName: 'x' }],
      ['an empty display name', { username: 'nour', displayName: '   ' }],
      ['no body', {}],
    ])('400 VALIDATION_ERROR for %s', async (_label, body) => {
      const { auth } = await player();

      const res = await http().put('/me/profile').set('Authorization', auth).send(body).expect(400);

      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });

    it('401 without a token', async () => {
      await http().put('/me/profile').send({ username: 'nour', displayName: 'Nour' }).expect(401);
    });

    it('only ever edits the caller: another player is untouched', async () => {
      const other = await createUser(db.prisma, { username: 'other_one', displayName: 'Other' });
      const { auth } = await player();

      await http()
        .put('/me/profile')
        .set('Authorization', auth)
        .send({ username: 'mine_two', displayName: 'Mine', id: other.id })
        .expect(200);

      const row = await db.prisma.user.findUniqueOrThrow({ where: { id: other.id } });
      expect(row).toMatchObject({ username: 'other_one', displayName: 'Other' });
    });

    it('429 USERNAME_COOLDOWN for a second change within 30 days, 200 afterwards', async () => {
      const { user, auth } = await player({ username: 'first_name' });
      const put = (username: string) =>
        http().put('/me/profile').set('Authorization', auth).send({ username, displayName: 'x' });

      await put('second_name').expect(200);
      const blocked = await put('third_name').expect(429);
      expect(errorCode(blocked.body)).toBe('USERNAME_COOLDOWN');
      // Renaming only the display name is not a username change.
      await put('second_name').expect(200);

      await db.prisma.user.update({
        where: { id: user.id },
        data: { usernameChangedAt: new Date(Date.now() - 31 * DAY_MS) },
      });
      await put('third_name').expect(200);
    });
  });
});
