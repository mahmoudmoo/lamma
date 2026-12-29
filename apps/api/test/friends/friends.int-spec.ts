import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import request from 'supertest';

import {
  ApiErrorSchema,
  FriendRequestSchema,
  FriendSchema,
  SendFriendRequestResultSchema,
  UserSearchResultSchema,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createFriendRequest, createFriendship, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

describe('Friends API (integration)', () => {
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
  async function player(username: string | null = null) {
    const user = await createUser(db.prisma, username === null ? {} : { username });
    const auth = `Bearer ${app.get(TokenService).signAccessToken(user.id)}`;
    return { user, auth };
  }
  /** Sends a request through the API and returns its id. */
  async function sendRequest(from: { auth: string }, toUserId: string): Promise<string> {
    const res = await http()
      .post('/friend-requests')
      .set('Authorization', from.auth)
      .send({ toUserId })
      .expect(201);
    const result = SendFriendRequestResultSchema.parse(res.body);
    if (result.status !== 'PENDING') {
      throw new Error('expected a pending request');
    }
    return result.request.id;
  }

  describe('every route needs a signed-in player', () => {
    it.each([
      ['get', '/users/search?q=ab'],
      ['post', '/friend-requests'],
      ['get', '/friend-requests?box=incoming'],
      ['post', `/friend-requests/${randomUUID()}/accept`],
      ['post', `/friend-requests/${randomUUID()}/decline`],
      ['delete', `/friend-requests/${randomUUID()}`],
      ['get', '/friends'],
      ['delete', `/friends/${randomUUID()}`],
    ] as const)('401 %s %s', async (method, path) => {
      const agent = http();
      const pending =
        method === 'get'
          ? agent.get(path)
          : method === 'post'
            ? agent.post(path)
            : agent.delete(path);
      const res = await pending.expect(401);
      expect(errorCode(res.body)).toBe('UNAUTHORIZED');
    });
  });

  describe('GET /users/search', () => {
    it('200: prefix match on usernames, public fields and relation, never yourself', async () => {
      const me = await player('nour_me');
      const friend = await player('nour.friend');
      const asked = await player('nour_asked');
      const asker = await player('nour_asker');
      await player('nourhan');
      await player('other');
      await createFriendship(db.prisma, me.user.id, friend.user.id);
      await createFriendRequest(db.prisma, me.user.id, asked.user.id);
      await createFriendRequest(db.prisma, asker.user.id, me.user.id);

      const res = await http()
        .get('/users/search')
        .query({ q: ' NOUR' })
        .set('Authorization', me.auth)
        .expect(200);

      const results = UserSearchResultSchema.array().parse(res.body);
      expect(results.map((r) => [r.username, r.relation])).toEqual([
        ['nour.friend', 'FRIEND'],
        ['nour_asked', 'REQUEST_SENT'],
        ['nour_asker', 'REQUEST_RECEIVED'],
        ['nourhan', 'NONE'],
      ]);
      const [first] = res.body as object[];
      expect(Object.keys(first ?? {}).sort()).toEqual(
        ['avatarUrl', 'displayName', 'id', 'relation', 'username'].sort(),
      );
    });

    it('treats "_" as an underscore, not a LIKE wildcard', async () => {
      const me = await player();
      await player('ab_c');
      await player('abxc');

      const res = await http()
        .get('/users/search')
        .query({ q: 'ab_' })
        .set('Authorization', me.auth)
        .expect(200);

      expect((res.body as { username: string }[]).map((r) => r.username)).toEqual(['ab_c']);
    });

    it('returns at most 20 players and skips players without a username', async () => {
      const me = await player();
      for (let i = 0; i < 22; i += 1) {
        await player(`zz_${String(i).padStart(2, '0')}`);
      }
      await createUser(db.prisma, { username: null });

      const res = await http()
        .get('/users/search')
        .query({ q: 'zz' })
        .set('Authorization', me.auth)
        .expect(200);

      expect(res.body).toHaveLength(20);
    });

    it.each(['a', 'a%', 'x'.repeat(21), ''])('400 for q=%j', async (q) => {
      const me = await player();
      const res = await http()
        .get('/users/search')
        .query({ q })
        .set('Authorization', me.auth)
        .expect(400);
      expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
    });

    it('429 after 30 searches in a minute for one player, others unaffected', async () => {
      const busy = await player();
      const calm = await player();
      for (let i = 0; i < 30; i += 1) {
        await http()
          .get('/users/search')
          .query({ q: 'ab' })
          .set('Authorization', busy.auth)
          .expect(200);
      }

      const limited = await http()
        .get('/users/search')
        .query({ q: 'ab' })
        .set('Authorization', busy.auth)
        .expect(429);
      expect(errorCode(limited.body)).toBe('RATE_LIMITED');
      await http()
        .get('/users/search')
        .query({ q: 'ab' })
        .set('Authorization', calm.auth)
        .expect(200);
    });
  });

  describe('POST /friend-requests', () => {
    it('201 PENDING, then it shows in both boxes', async () => {
      const me = await player('sender');
      const them = await player('receiver');

      const res = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: them.user.id })
        .expect(201);

      const result = SendFriendRequestResultSchema.parse(res.body);
      expect(result).toMatchObject({
        status: 'PENDING',
        request: { direction: 'OUTGOING', user: { id: them.user.id, username: 'receiver' } },
      });
      const incoming = await http()
        .get('/friend-requests')
        .query({ box: 'incoming' })
        .set('Authorization', them.auth)
        .expect(200);
      const outgoing = await http()
        .get('/friend-requests')
        .query({ box: 'outgoing' })
        .set('Authorization', me.auth)
        .expect(200);
      expect(FriendRequestSchema.array().parse(incoming.body)).toMatchObject([
        { direction: 'INCOMING', user: { id: me.user.id, username: 'sender' } },
      ]);
      expect(FriendRequestSchema.array().parse(outgoing.body)).toHaveLength(1);
    });

    it('400 CANNOT_BEFRIEND_SELF and 400 for a malformed id', async () => {
      const me = await player();

      const self = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: me.user.id })
        .expect(400);
      const malformed = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: 'nour' })
        .expect(400);

      expect(errorCode(self.body)).toBe('CANNOT_BEFRIEND_SELF');
      expect(errorCode(malformed.body)).toBe('VALIDATION_ERROR');
    });

    it('404 for an unknown player or one still onboarding', async () => {
      const me = await player();
      const onboarding = await createUser(db.prisma, { username: null });

      for (const toUserId of [randomUUID(), onboarding.id]) {
        const res = await http()
          .post('/friend-requests')
          .set('Authorization', me.auth)
          .send({ toUserId })
          .expect(404);
        expect(errorCode(res.body)).toBe('NOT_FOUND');
      }
    });

    it('403 while the sender has no username yet', async () => {
      const me = await createUser(db.prisma, { username: null });
      const them = await player();

      await http()
        .post('/friend-requests')
        .set('Authorization', `Bearer ${app.get(TokenService).signAccessToken(me.id)}`)
        .send({ toUserId: them.user.id })
        .expect(403);
    });

    it('409 REQUEST_EXISTS and 409 ALREADY_FRIENDS', async () => {
      const me = await player();
      const asked = await player();
      const friend = await player();
      await sendRequest(me, asked.user.id);
      await createFriendship(db.prisma, me.user.id, friend.user.id);

      const again = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: asked.user.id })
        .expect(409);
      const friends = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: friend.user.id })
        .expect(409);

      expect(errorCode(again.body)).toBe('REQUEST_EXISTS');
      expect(errorCode(friends.body)).toBe('ALREADY_FRIENDS');
    });

    it('409 TOO_MANY_PENDING_REQUESTS past 50 pending', async () => {
      const me = await player();
      for (let i = 0; i < 50; i += 1) {
        const other = await createUser(db.prisma);
        await createFriendRequest(db.prisma, me.user.id, other.id);
      }
      const next = await player();

      const res = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: next.user.id })
        .expect(409);
      expect(errorCode(res.body)).toBe('TOO_MANY_PENDING_REQUESTS');
    });

    it('200 ACCEPTED when they had already asked: the requests meet', async () => {
      const me = await player('mutual_a');
      const them = await player('mutual_b');
      await sendRequest(them, me.user.id);

      const res = await http()
        .post('/friend-requests')
        .set('Authorization', me.auth)
        .send({ toUserId: them.user.id })
        .expect(200);

      expect(SendFriendRequestResultSchema.parse(res.body)).toMatchObject({
        status: 'ACCEPTED',
        friend: { id: them.user.id, presence: 'OFFLINE' },
      });
      const theirFriends = await http().get('/friends').set('Authorization', them.auth).expect(200);
      expect((theirFriends.body as { id: string }[]).map((f) => f.id)).toEqual([me.user.id]);
      const theirOutgoing = await http()
        .get('/friend-requests')
        .query({ box: 'outgoing' })
        .set('Authorization', them.auth)
        .expect(200);
      expect(theirOutgoing.body).toEqual([]);
    });

    it('crossed requests sent at the same moment make exactly one friendship', async () => {
      const a = await player();
      const b = await player();

      const [ab, ba] = await Promise.all([
        http().post('/friend-requests').set('Authorization', a.auth).send({ toUserId: b.user.id }),
        http().post('/friend-requests').set('Authorization', b.auth).send({ toUserId: a.user.id }),
      ]);

      expect([ab.status, ba.status].sort()).toEqual([200, 201]);
      expect(await db.prisma.friendship.count()).toBe(1);
      expect(await db.prisma.friendRequest.count({ where: { status: 'PENDING' } })).toBe(0);
    });
  });

  describe('accept, decline, cancel', () => {
    it('accept: 200 the new friend, both see each other', async () => {
      const me = await player('acc_me');
      const them = await player('acc_them');
      const id = await sendRequest(them, me.user.id);

      const res = await http()
        .post(`/friend-requests/${id}/accept`)
        .set('Authorization', me.auth)
        .expect(200);

      expect(FriendSchema.parse(res.body)).toMatchObject({
        id: them.user.id,
        username: 'acc_them',
      });
      const mine = await http().get('/friends').set('Authorization', me.auth).expect(200);
      const theirs = await http().get('/friends').set('Authorization', them.auth).expect(200);
      expect(
        FriendSchema.array()
          .parse(mine.body)
          .map((f) => f.id),
      ).toEqual([them.user.id]);
      expect(
        FriendSchema.array()
          .parse(theirs.body)
          .map((f) => f.id),
      ).toEqual([me.user.id]);
    });

    it("404 on someone else's request, the sender's own, or an answered one", async () => {
      const me = await player();
      const them = await player();
      const stranger = await player();
      const id = await sendRequest(them, me.user.id);

      for (const actor of [stranger, them]) {
        await http()
          .post(`/friend-requests/${id}/accept`)
          .set('Authorization', actor.auth)
          .expect(404);
        await http()
          .post(`/friend-requests/${id}/decline`)
          .set('Authorization', actor.auth)
          .expect(404);
      }
      await http().delete(`/friend-requests/${id}`).set('Authorization', stranger.auth).expect(404);
      await http().delete(`/friend-requests/${id}`).set('Authorization', me.auth).expect(404);

      await http().post(`/friend-requests/${id}/decline`).set('Authorization', me.auth).expect(204);
      await http().post(`/friend-requests/${id}/accept`).set('Authorization', me.auth).expect(404);
      await http()
        .post(`/friend-requests/${randomUUID()}/accept`)
        .set('Authorization', me.auth)
        .expect(404);
      await http()
        .post('/friend-requests/not-a-uuid/accept')
        .set('Authorization', me.auth)
        .expect(400);
    });

    it('decline then re-request: the sender may ask again', async () => {
      const me = await player();
      const them = await player();
      const first = await sendRequest(them, me.user.id);
      await http()
        .post(`/friend-requests/${first}/decline`)
        .set('Authorization', me.auth)
        .expect(204);

      const incoming = await http()
        .get('/friend-requests')
        .query({ box: 'incoming' })
        .set('Authorization', me.auth)
        .expect(200);
      expect(incoming.body).toEqual([]);

      const second = await sendRequest(them, me.user.id);
      expect(second).toBe(first);
      const again = await http()
        .get('/friend-requests')
        .query({ box: 'incoming' })
        .set('Authorization', me.auth)
        .expect(200);
      expect(again.body).toHaveLength(1);
    });

    it('cancel: 204 removes my pending request', async () => {
      const me = await player();
      const them = await player();
      const id = await sendRequest(me, them.user.id);

      await http().delete(`/friend-requests/${id}`).set('Authorization', me.auth).expect(204);

      const incoming = await http()
        .get('/friend-requests')
        .query({ box: 'incoming' })
        .set('Authorization', them.auth)
        .expect(200);
      expect(incoming.body).toEqual([]);
    });

    it('400 for a missing or unknown box', async () => {
      const me = await player();
      await http().get('/friend-requests').set('Authorization', me.auth).expect(400);
      await http()
        .get('/friend-requests')
        .query({ box: 'all' })
        .set('Authorization', me.auth)
        .expect(400);
    });
  });

  describe('friends', () => {
    it('GET lists friends alphabetically with since and presence', async () => {
      const me = await player();
      const zed = await player('zed_f');
      const amy = await player('amy_f');
      await createFriendship(db.prisma, me.user.id, zed.user.id);
      await createFriendship(db.prisma, amy.user.id, me.user.id);

      const res = await http().get('/friends').set('Authorization', me.auth).expect(200);

      expect(
        FriendSchema.array()
          .parse(res.body)
          .map((f) => [f.username, f.presence]),
      ).toEqual([
        ['amy_f', 'OFFLINE'],
        ['zed_f', 'OFFLINE'],
      ]);
    });

    it('DELETE: 204 for either friend, 404 when not friends, then they can ask again', async () => {
      const me = await player();
      const them = await player();
      const id = await sendRequest(them, me.user.id);
      await http().post(`/friend-requests/${id}/accept`).set('Authorization', me.auth).expect(200);

      await http().delete(`/friends/${them.user.id}`).set('Authorization', me.auth).expect(204);
      await http().delete(`/friends/${me.user.id}`).set('Authorization', them.auth).expect(404);
      await http().delete(`/friends/${me.user.id}`).set('Authorization', me.auth).expect(404);
      await http().delete('/friends/nope').set('Authorization', me.auth).expect(400);

      const mine = await http().get('/friends').set('Authorization', me.auth).expect(200);
      expect(mine.body).toEqual([]);
      await sendRequest(them, me.user.id);
    });
  });
});
