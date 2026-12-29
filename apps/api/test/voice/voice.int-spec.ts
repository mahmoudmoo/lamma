import { randomUUID } from 'node:crypto';

import { JwtService } from '@nestjs/jwt';
import { Test } from '@nestjs/testing';
import request from 'supertest';

import {
  ApiErrorSchema,
  CreateRoomResultSchema,
  VoiceTokenSchema,
  voiceRoomName,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { FAKE_VOICE_CREDENTIALS } from '../../src/voice/fake-voice.provider';
import { useTestDatabase } from '../db';
import { createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

describe('Voice tokens (integration)', () => {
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
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    return { id: user.id, auth: `Bearer ${app.get(TokenService).signAccessToken(user.id)}` };
  }

  async function lobby() {
    const host = await player();
    const res = await http().post('/rooms').set('Authorization', host.auth).expect(201);
    return { host, room: CreateRoomResultSchema.parse(res.body) };
  }

  const tokenFor = (roomId: string, auth?: string) => {
    const req = http().post(`/rooms/${roomId}/voice-token`);
    return auth === undefined ? req : req.set('Authorization', auth);
  };

  it('needs a token and a room id', async () => {
    await tokenFor(randomUUID()).expect(401);
    const { host } = await lobby();
    const bad = await tokenFor('not-a-room', host.auth).expect(400);
    expect(ApiErrorSchema.parse(bad.body).error.code).toBe('VALIDATION_ERROR');
  });

  it("gives a member an hour of audio in this room's call only", async () => {
    const { host, room } = await lobby();
    const res = await tokenFor(room.id, host.auth).expect(200);
    const voice = VoiceTokenSchema.parse(res.body);

    expect(voice).toMatchObject({
      url: FAKE_VOICE_CREDENTIALS.url,
      roomName: voiceRoomName(room.id),
    });
    const claims = new JwtService({ secret: FAKE_VOICE_CREDENTIALS.apiSecret }).verify<{
      iss: string;
      sub: string;
      exp: number;
      iat: number;
      video: Record<string, unknown>;
    }>(voice.token);
    expect(claims).toMatchObject({ iss: FAKE_VOICE_CREDENTIALS.apiKey, sub: host.id });
    expect(claims.exp - claims.iat).toBe(3600);
    expect(new Date(claims.exp * 1000).toISOString()).toBe(voice.expiresAt);
    expect(claims.video).toEqual({
      room: voiceRoomName(room.id),
      roomJoin: true,
      canPublish: true,
      canSubscribe: true,
      canPublishData: false,
      canPublishSources: ['microphone'],
    });
  });

  it('refuses strangers, missing rooms and players who were kicked, with the same 404', async () => {
    const { host, room } = await lobby();
    const stranger = await player();
    for (const [roomId, auth] of [
      [room.id, stranger.auth],
      [randomUUID(), host.auth],
    ] as const) {
      const res = await tokenFor(roomId, auth).expect(404);
      expect(ApiErrorSchema.parse(res.body).error).toEqual({
        code: 'NOT_FOUND',
        message: 'Room not found',
        requestId: expect.any(String) as unknown,
      });
    }

    const guest = await player();
    await http()
      .post('/rooms/join')
      .set('Authorization', guest.auth)
      .send({ code: room.code })
      .expect(200);
    await tokenFor(room.id, guest.auth).expect(200);
    await db.prisma.roomSeat.updateMany({
      where: { roomId: room.id, userId: guest.id },
      data: { userId: null },
    });
    await tokenFor(room.id, guest.auth).expect(404);
  });
});
