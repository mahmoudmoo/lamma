import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import request from 'supertest';

import { DEFAULT_RULE_CONFIG, commitDeck, verifyDeck } from '@lamma/engine';
import { ApiErrorSchema, MatchDetailSchema, MatchHistoryPageSchema } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createGameSnapshot, createMatch, createRoom, createRound, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

const RANKING = [
  { seat: 1, total: 40, place: 1 },
  { seat: 0, total: 31, place: 2 },
  { seat: 2, total: 31, place: 2 },
  { seat: 3, total: -5, place: 4 },
];

describe('Match history (integration)', () => {
  const db = useTestDatabase();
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

  async function player(username: string) {
    const user = await createUser(db.prisma, { username });
    return { id: user.id, auth: `Bearer ${app.get(TokenService).signAccessToken(user.id)}` };
  }

  /** A match that ended `minutesAgo` (null: still playing), seats 0 and 1 human, 2 and 3 bots. */
  async function playedMatch(
    roomId: string,
    seats: [string, string],
    minutesAgo: number | null,
    finished = true,
  ) {
    const endedAt = minutesAgo === null ? null : new Date(Date.now() - minutesAgo * 60_000);
    return createMatch(db.prisma, roomId, {
      startedAt: new Date(Date.now() - 120 * 60_000),
      endedAt,
      ...(finished && endedAt !== null
        ? { finalScores: { totals: [31, 40, 31, -5], ranking: RANKING } }
        : {}),
      players: {
        create: [
          { seat: 0, userId: seats[0] },
          { seat: 1, userId: seats[1] },
          { seat: 2, botLevel: 'NORMAL' },
          { seat: 3, botLevel: 'EASY' },
        ],
      },
    });
  }

  it('needs a token', async () => {
    await http().get('/matches?mine=1').expect(401);
    await http().get(`/matches/${randomUUID()}`).expect(401);
  });

  it('pages my finished matches newest first, without abandoned or live ones', async () => {
    const [ali, nour, sam] = [await player('ali'), await player('nour'), await player('sam')];
    const room = await createRoom(db.prisma, ali.id);
    const ids: string[] = [];
    for (const minutesAgo of [30, 10, 20]) {
      ids.push((await playedMatch(room.id, [ali.id, nour.id], minutesAgo)).id);
    }
    await playedMatch(room.id, [ali.id, nour.id], 5, false); // abandoned
    await playedMatch(room.id, [ali.id, nour.id], null); // still playing
    await playedMatch(room.id, [sam.id, nour.id], 1); // not Ali's

    const first = await http()
      .get('/matches?mine=1&limit=2')
      .set('Authorization', ali.auth)
      .expect(200);
    const page1 = MatchHistoryPageSchema.parse(first.body);
    expect(page1.items.map((m) => m.id)).toEqual([ids[1], ids[2]]);
    expect(page1.items[0]).toMatchObject({
      gameType: 'ESTIMATION',
      mySeat: 0,
      myPlace: 2,
      standings: RANKING,
    });
    expect(page1.items[0]?.players.map((p) => p.user?.username ?? p.botLevel)).toEqual([
      'ali',
      'nour',
      'NORMAL',
      'EASY',
    ]);

    const second = await http()
      .get('/matches')
      .query({ mine: '1', limit: 2, cursor: page1.nextCursor })
      .set('Authorization', ali.auth)
      .expect(200);
    const page2 = MatchHistoryPageSchema.parse(second.body);
    expect(page2).toEqual({
      items: [expect.objectContaining({ id: ids[0] }) as unknown],
      nextCursor: null,
    });

    const asNour = await http().get('/matches').set('Authorization', nour.auth).expect(200);
    expect(MatchHistoryPageSchema.parse(asNour.body).items[0]).toMatchObject({
      mySeat: 1,
      myPlace: 1,
    });

    const badCursor = await http()
      .get('/matches?cursor=nope')
      .set('Authorization', ali.auth)
      .expect(400);
    expect(ApiErrorSchema.parse(badCursor.body).error.code).toBe('BAD_REQUEST');
    await http().get('/matches?limit=51').set('Authorization', ali.auth).expect(400);
  });

  it('shows a match round by round to its players only, deals checkable once revealed', async () => {
    const [ali, nour, sam] = [await player('ali'), await player('nour'), await player('sam')];
    const room = await createRoom(db.prisma, ali.id);
    const match = await playedMatch(room.id, [ali.id, nour.id], 3);
    const deck = Array.from({ length: 52 }, (_, card) => (card * 7) % 52);
    const { commitment, salt } = commitDeck(deck);
    await createRound(db.prisma, match.id, 2);
    await createRound(db.prisma, match.id, 1, {
      commitment,
      revealedDeck: deck,
      revealedSalt: salt,
      call: { caller: 1, contract: { tricks: 5, trump: 'hearts' } },
      estimates: [3, 5, 0, null],
      tricks: [3, 5, 1, 4],
      scores: [13, 15, -1, -4],
    });

    // The rules it started with, as the engine kept them (LAM-68).
    await createGameSnapshot(db.prisma, match.id, {
      state: {
        config: {
          ...DEFAULT_RULE_CONFIG,
          scoring: { ...DEFAULT_RULE_CONFIG.scoring },
          rounds: 9,
          turnTimeoutMs: 45_000,
        },
      },
    });

    const res = await http()
      .get(`/matches/${match.id}`)
      .set('Authorization', nour.auth)
      .expect(200);
    const detail = MatchDetailSchema.parse(res.body);
    expect(detail).toMatchObject({ id: match.id, roomId: room.id, mySeat: 1, standings: RANKING });
    expect(detail.gameType).toBe('ESTIMATION');
    expect(detail.rules).toMatchObject({ rounds: 9, turnSeconds: 45, minCall: 4, dashCall: true });
    expect(detail.rounds.map((r) => r.number)).toEqual([1, 2]);
    expect(detail.rounds[1]).toMatchObject({ deckOrder: null, salt: null, scores: null });
    const [scored] = detail.rounds;
    expect(scored?.call).toEqual({ caller: 1, contract: { tricks: 5, trump: 'hearts' } });
    // The app can check the deal against the commitment published before calling.
    expect(verifyDeck(scored?.deckOrder ?? [], scored?.salt ?? '', scored?.commitment ?? '')).toBe(
      true,
    );

    // Not a player of it: the same 404 as a match that does not exist.
    const hidden = await http()
      .get(`/matches/${match.id}`)
      .set('Authorization', sam.auth)
      .expect(404);
    expect(ApiErrorSchema.parse(hidden.body).error.code).toBe('NOT_FOUND');
    await http().get(`/matches/${randomUUID()}`).set('Authorization', sam.auth).expect(404);
    await http().get('/matches/nope').set('Authorization', sam.auth).expect(400);
  });
});
