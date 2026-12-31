import { Test } from '@nestjs/testing';
import request from 'supertest';

import { ApiErrorSchema, WalletSchema } from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { MatchRepository } from '../../src/match/match.repository';
import { useTestDatabase } from '../db';
import { createMatch, createRoom, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

describe('Rating, coins and the shop (integration, Dec 31)', () => {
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

  async function player() {
    const user = await createUser(db.prisma);
    return { id: user.id, auth: `Bearer ${app.get(TokenService).signAccessToken(user.id)}` };
  }

  async function wallet(who: { auth: string }) {
    const res = await http().get('/me/wallet').set('Authorization', who.auth).expect(200);
    return WalletSchema.parse(res.body);
  }

  /** An Estimation match dealt to [users] (null: a bot) that ends with [ranking]. */
  async function finishedMatch(
    users: readonly (string | null)[],
    ranking: readonly { seat: number; place: number }[],
    gameType: 'ESTIMATION' | 'TARNEEB' = 'ESTIMATION',
  ) {
    const host = users.find((id) => id !== null) ?? (await player()).id;
    const room = await createRoom(db.prisma, host, { status: 'PLAYING', gameType });
    const match = await createMatch(db.prisma, room.id, {
      gameType,
      players: {
        create: users.map((userId, seat) =>
          userId === null ? { seat, botLevel: 'NORMAL' as const } : { seat, userId },
        ),
      },
    });
    const finalScores = {
      totals: [0, 0, 0, 0],
      ranking: ranking.map((row) => ({ ...row, total: 0 })),
    };
    await app.get(MatchRepository).finish(match.id, finalScores);
    return { match, finalScores };
  }

  it('a new player has no rating, no coins and the free look', async () => {
    const me = await player();
    await expect(wallet(me)).resolves.toEqual({ rating: 0, coins: 0, looks: ['classic-felt'] });
  });

  it('a finished Estimation match scores every player by the place they finished, once', async () => {
    const [king, subKing, subKoz, koz] = [
      await player(),
      await player(),
      await player(),
      await player(),
    ];
    const { match, finalScores } = await finishedMatch(
      [subKing.id, king.id, koz.id, subKoz.id],
      [
        { seat: 1, place: 1 },
        { seat: 0, place: 2 },
        { seat: 3, place: 3 },
        { seat: 2, place: 4 },
      ],
    );
    await expect(wallet(king)).resolves.toMatchObject({ rating: 3, coins: 10 });
    await expect(wallet(subKing)).resolves.toMatchObject({ rating: 1, coins: 2 });
    await expect(wallet(subKoz)).resolves.toMatchObject({ rating: -1, coins: 0 });
    await expect(wallet(koz)).resolves.toMatchObject({ rating: -3, coins: 0 });
    const seats = await db.prisma.matchPlayer.findMany({
      where: { matchId: match.id },
      orderBy: { seat: 'asc' },
      select: { ratingChange: true, coinsEarned: true },
    });
    expect(seats).toEqual([
      { ratingChange: 1, coinsEarned: 2 },
      { ratingChange: 3, coinsEarned: 10 },
      { ratingChange: -3, coinsEarned: 0 },
      { ratingChange: -1, coinsEarned: 0 },
    ]);

    // Ending the same match again scores nobody twice.
    await app.get(MatchRepository).finish(match.id, finalScores);
    await expect(wallet(king)).resolves.toMatchObject({ rating: 3, coins: 10 });
  });

  it('tied players share a place and score alike; bots and Tarneeb score nothing', async () => {
    const [a, b] = [await player(), await player()];
    await finishedMatch(
      [a.id, b.id, null, null],
      [
        { seat: 0, place: 1 },
        { seat: 1, place: 1 },
        { seat: 2, place: 3 },
        { seat: 3, place: 4 },
      ],
    );
    await expect(wallet(a)).resolves.toMatchObject({ rating: 3, coins: 10 });
    await expect(wallet(b)).resolves.toMatchObject({ rating: 3, coins: 10 });

    const c = await player();
    await finishedMatch(
      [c.id, null, null, null],
      [
        { seat: 0, place: 1 },
        { seat: 1, place: 2 },
      ],
      'TARNEEB',
    );
    await expect(wallet(c)).resolves.toMatchObject({ rating: 0, coins: 0 });
  });

  it('the shop sells a look for coins, once, and never below zero', async () => {
    const me = await player();
    const poor = await http()
      .post('/shop/looks/coffee-shop')
      .set('Authorization', me.auth)
      .expect(409);
    expect(ApiErrorSchema.parse(poor.body).error.code).toBe('NOT_ENOUGH_COINS');

    await db.prisma.user.update({ where: { id: me.id }, data: { coins: 120 } });
    const bought = await http()
      .post('/shop/looks/coffee-shop')
      .set('Authorization', me.auth)
      .expect(200);
    expect(WalletSchema.parse(bought.body)).toEqual({
      rating: 0,
      coins: 70,
      looks: ['classic-felt', 'coffee-shop'],
    });
    // Twice at once: still one purchase.
    await Promise.all([
      http().post('/shop/looks/coffee-shop').set('Authorization', me.auth).expect(200),
      http().post('/shop/looks/coffee-shop').set('Authorization', me.auth).expect(200),
    ]);
    await expect(wallet(me)).resolves.toMatchObject({ coins: 70 });

    const dear = await http().post('/shop/looks/space').set('Authorization', me.auth).expect(409);
    expect(ApiErrorSchema.parse(dear.body).error.code).toBe('NOT_ENOUGH_COINS');
    await http().post('/shop/looks/classic-felt').set('Authorization', me.auth).expect(404);
    await http().post('/shop/looks/no-such-look').set('Authorization', me.auth).expect(404);
    await http().get('/me/wallet').expect(401);
  });
});
