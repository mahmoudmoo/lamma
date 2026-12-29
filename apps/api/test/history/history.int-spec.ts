import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import request from 'supertest';

import {
  commitDeck,
  createMatch as dealMatch,
  estimationGame,
  resolveRuleConfig,
  verifyDeck,
} from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';
import {
  ApiErrorSchema,
  MatchDetailSchema,
  MatchHistoryPageSchema,
  STANDARD_SCORING_RULES,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { RoomStatus } from '../../src/generated/prisma/client';
import { MatchService } from '../../src/match/match.service';
import { MATCH_TIMING, type MatchTiming } from '../../src/match/match.tokens';
import { useTestDatabase } from '../db';
import {
  createBotSeat,
  createGameSnapshot,
  createHumanSeat,
  createMatch,
  createRoom,
  createRound,
  createUser,
  DEFAULT_RULE_CONFIG,
} from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

/** Fast bots and a short turn timer, so a whole match plays itself in real time. */
const TIMING: MatchTiming = {
  botDelayMinMs: 1,
  botDelayMaxMs: 2,
  betweenRoundsMs: 1,
  turnTimeoutMs: 5,
};

const RANKING = [
  { seat: 1, total: 40, place: 1 },
  { seat: 0, total: 31, place: 2 },
  { seat: 2, total: 31, place: 2 },
  { seat: 3, total: -5, place: 4 },
];

describe('Match history (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MATCH_TIMING)
      .useValue(TIMING)
      .compile();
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

  // LAM-77: nothing here is written by hand, so what the runtime stores and what the endpoint
  // promises can't drift apart unnoticed.
  it('opens a match the runtime played, with its rounds, scores and rules', async () => {
    const ali = await player('ali');
    const rules = {
      ...DEFAULT_RULE_CONFIG,
      rounds: 3,
      minCall: 5,
      allPass: 'dealerMustCall' as const,
      turnSeconds: 45,
      riskRule: false,
      scoring: { ...STANDARD_SCORING_RULES, dashCall: 70 },
    };
    const room = await createRoom(db.prisma, ali.id, {
      status: RoomStatus.PLAYING,
      ruleConfig: rules,
    });
    await createHumanSeat(db.prisma, room.id, 0, ali.id, { ready: true });
    for (const seat of [1, 2, 3]) {
      await createBotSeat(db.prisma, room.id, seat);
    }
    // The seats as dealt, which the rooms service records when the host starts.
    const { id } = await createMatch(db.prisma, room.id, {
      players: {
        create: [
          { seat: 0, userId: ali.id },
          ...[1, 2, 3].map((seat) => ({ seat, botLevel: 'NORMAL' as const })),
        ],
      },
    });
    await app.get(MatchService).start(id);
    const ended = async () =>
      (await db.prisma.match.findUniqueOrThrow({ where: { id } })).endedAt !== null;
    while (!(await ended())) {
      await new Promise((resolve) => setTimeout(resolve, 20));
    }

    const res = await http().get(`/matches/${id}`).set('Authorization', ali.auth).expect(200);
    const detail = MatchDetailSchema.parse(res.body);

    expect(detail.rules).toEqual(rules);
    expect(detail.rounds.map((r) => r.number)).toEqual([1, 2, 3]);
    const stored = await db.prisma.round.findMany({
      where: { matchId: id },
      orderBy: { number: 'asc' },
    });
    expect(detail.rounds.map((r) => r.scores)).toEqual(
      stored.map((round) => (round.scores as { total: number }[]).map((score) => score.total)),
    );
    // Seat by seat, the rounds add up to the final standings.
    for (const { seat, total } of detail.standings ?? []) {
      expect(detail.rounds.reduce((sum, r) => sum + (r.scores?.at(seat) ?? NaN), 0)).toBe(total);
    }
  }, 60_000);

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
      // As the engine scores a seat and the runtime stores it.
      scores: [13, 15, -1, -4].map((total, seat) => ({
        seat,
        role: 'estimator',
        estimate: 3,
        tricks: 3,
        made: total > 0,
        rows: [],
        total,
      })),
    });

    // The rules it started with, as the engine kept them (LAM-68).
    const config = resolveRuleConfig({ rounds: 9, turnTimeoutMs: 45_000 });
    const { state } = dealMatch(config, { rng: new SeededRng(1) }, 0);
    await createGameSnapshot(db.prisma, match.id, {
      state: estimationGame.toSnapshot(state) as object,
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
    expect(detail.rounds[0]?.scores).toEqual([13, 15, -1, -4]);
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
