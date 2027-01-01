import { Test } from '@nestjs/testing';
import request from 'supertest';

import {
  ApiErrorSchema,
  CreateRoomResultSchema,
  DEFAULT_ROOM_RULES,
  DEFAULT_TARNEEB_RULES,
  DefaultRulesSchema,
  LobbyStateSchema,
  RoomRulesSchema,
  TarneebRulesSchema,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

const NINE = {
  ...DEFAULT_ROOM_RULES,
  rounds: 9,
  turnSeconds: 45,
  allPass: 'dealerMustCall',
  scoring: { ...DEFAULT_ROOM_RULES.scoring, dashCall: 100 },
};

describe('House rules (integration)', () => {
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

  async function host() {
    const user = await createUser(db.prisma, { username: 'mahmoud' });
    return { id: user.id, auth: `Bearer ${app.get(TokenService).signAccessToken(user.id)}` };
  }

  it('needs a token', async () => {
    await http().get('/rules/standard').expect(401);
    await http().get('/me/default-rules').expect(401);
    await http().put('/me/default-rules').send({ ruleConfig: NINE }).expect(401);
    await http().delete('/me/default-rules').expect(401);
  });

  it('serves the standard rules', async () => {
    const { auth } = await host();
    const res = await http().get('/rules/standard').set('Authorization', auth).expect(200);
    expect(RoomRulesSchema.parse(res.body)).toEqual(DEFAULT_ROOM_RULES);
  });

  it('keeps the default rules of each game apart (LAM-74)', async () => {
    const { id, auth } = await host();
    const url = '/me/default-rules';
    const standard = await http()
      .get('/rules/standard?gameType=TARNEEB')
      .set('Authorization', auth)
      .expect(200);
    expect(TarneebRulesSchema.parse(standard.body)).toEqual(DEFAULT_TARNEEB_RULES);

    const mine = { ...DEFAULT_TARNEEB_RULES, targetScore: 61, minBid: 8 };
    const put = (body: object) => http().put(url).set('Authorization', auth).send(body);
    const get = async (query = '') => {
      const res = await http().get(`${url}${query}`).set('Authorization', auth).expect(200);
      return DefaultRulesSchema.parse(res.body);
    };
    await put({ ruleConfig: NINE }).expect(200);
    await put({ gameType: 'TARNEEB', ruleConfig: mine }).expect(200);
    await put({ gameType: 'TARNEEB', ruleConfig: NINE }).expect(400);
    expect(await get()).toEqual({ ruleConfig: NINE, custom: true });
    expect(await get('?gameType=TARNEEB')).toEqual({ ruleConfig: mine, custom: true });

    // A new Tarneeb room starts with them.
    const opened = await http()
      .post('/rooms')
      .set('Authorization', auth)
      .set('x-lamma-games', 'ESTIMATION,TARNEEB')
      .send({ gameType: 'TARNEEB' })
      .expect(201);
    const room = await db.prisma.room.findUniqueOrThrow({
      where: { id: CreateRoomResultSchema.parse(opened.body).id },
    });
    expect(room).toMatchObject({ hostId: id, gameType: 'TARNEEB', ruleConfig: mine });

    await http().delete(`${url}?gameType=TARNEEB`).set('Authorization', auth).expect(200);
    expect(await get('?gameType=TARNEEB')).toEqual({
      ruleConfig: DEFAULT_TARNEEB_RULES,
      custom: false,
    });
    expect(await get()).toEqual({ ruleConfig: NINE, custom: true });
  });

  it('rules belong to a game: Estimation when none is named, 400 for one that does not exist', async () => {
    const { auth } = await host();
    const named = await http()
      .get('/rules/standard?gameType=ESTIMATION')
      .set('Authorization', auth)
      .expect(200);
    expect(RoomRulesSchema.parse(named.body)).toEqual(DEFAULT_ROOM_RULES);
    const saved = await http()
      .put('/me/default-rules')
      .set('Authorization', auth)
      .send({ gameType: 'ESTIMATION', ruleConfig: NINE })
      .expect(200);
    expect(DefaultRulesSchema.parse(saved.body)).toEqual({ ruleConfig: NINE, custom: true });

    const refused = [
      await http().get('/rules/standard?gameType=HAND').set('Authorization', auth),

      await http().get('/me/default-rules?gameType=HAND').set('Authorization', auth),
      await http().delete('/me/default-rules?gameType=HAND').set('Authorization', auth),
      await http()
        .put('/me/default-rules')
        .set('Authorization', auth)
        .send({ gameType: 'HAND', ruleConfig: NINE }),
      // Rules of another game under Estimation's name.
      await http()
        .put('/me/default-rules')
        .set('Authorization', auth)
        .send({ ruleConfig: { target: 41, turnSeconds: 30 } }),
    ];
    for (const res of refused) {
      expect(res.status).toBe(400);
      expect(ApiErrorSchema.parse(res.body).error.code).toBe('VALIDATION_ERROR');
    }
    const kept = await http().get('/me/default-rules').set('Authorization', auth).expect(200);
    expect(DefaultRulesSchema.parse(kept.body)).toEqual({ ruleConfig: NINE, custom: true });
  });

  it('a saved default is what the host’s next room starts with, until they reset it', async () => {
    const me = await host();
    const before = await http().get('/me/default-rules').set('Authorization', me.auth).expect(200);
    expect(DefaultRulesSchema.parse(before.body)).toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });

    const bad = await http()
      .put('/me/default-rules')
      .set('Authorization', me.auth)
      .send({ ruleConfig: { ...NINE, minCall: 9 } })
      .expect(400);
    expect(ApiErrorSchema.parse(bad.body).error.code).toBe('VALIDATION_ERROR');

    const saved = await http()
      .put('/me/default-rules')
      .set('Authorization', me.auth)
      .send({ ruleConfig: NINE })
      .expect(200);
    expect(DefaultRulesSchema.parse(saved.body)).toEqual({ ruleConfig: NINE, custom: true });
    await expect(
      db.prisma.user.findUnique({ where: { id: me.id }, select: { defaultRuleConfig: true } }),
    ).resolves.toEqual({ defaultRuleConfig: NINE });

    const created = await http().post('/rooms').set('Authorization', me.auth).expect(201);
    const { id } = CreateRoomResultSchema.parse(created.body);
    const lobby = await http().get(`/rooms/${id}`).set('Authorization', me.auth).expect(200);
    expect(LobbyStateSchema.parse(lobby.body).rules).toEqual(NINE);

    const reset = await http()
      .delete('/me/default-rules')
      .set('Authorization', me.auth)
      .expect(200);
    expect(DefaultRulesSchema.parse(reset.body)).toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });
    await expect(
      db.prisma.user.findUnique({ where: { id: me.id }, select: { defaultRuleConfig: true } }),
    ).resolves.toEqual({ defaultRuleConfig: null });
  });
});
