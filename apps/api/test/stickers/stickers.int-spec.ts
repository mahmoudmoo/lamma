import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import sharp from 'sharp';
import request from 'supertest';

import {
  ApiErrorSchema,
  BUILT_IN_STICKERS,
  STICKER_MAX_BYTES,
  STICKER_QUOTA,
  StickerListSchema,
  StickerSchema,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { StorageProvider } from '../../src/storage/storage.provider';
import { useTestDatabase } from '../db';
import {
  createChatMessage,
  createFriendship,
  createRoom,
  createSticker,
  createUser,
  seedBuiltInStickers,
} from '../factories';

import type { FakeStorage } from '../../src/storage/fake-storage.provider';
import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

const image = (format: 'png' | 'webp' | 'gif' | 'jpeg' = 'png', width = 900, height = 600) =>
  sharp({ create: { width, height, channels: 4, background: { r: 226, g: 163, b: 59, alpha: 1 } } })
    .toFormat(format)
    .toBuffer();

describe('Stickers API (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;
  let storage: FakeStorage;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.init();
    storage = app.get<StorageProvider, FakeStorage>(StorageProvider);
  });

  beforeEach(async () => {
    await seedBuiltInStickers(db.prisma);
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  async function player() {
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    const auth = `Bearer ${app.get(TokenService).signAccessToken(user.id)}`;
    return { id: user.id, auth };
  }
  const upload = (auth: string, data: Buffer, filename = 'sticker.png') =>
    http().post('/stickers').set('Authorization', auth).attach('file', data, filename);
  const list = async (auth: string) =>
    StickerListSchema.parse(
      (await http().get('/stickers').set('Authorization', auth).expect(200)).body,
    );

  it('401 on every route without a token', async () => {
    const id = randomUUID();
    await http().get('/stickers').expect(401);
    await http()
      .post('/stickers')
      .attach('file', await image(), 's.png')
      .expect(401);
    await http().post(`/stickers/${id}/save`).expect(401);
    await http().delete(`/stickers/${id}`).expect(401);
  });

  it('lists the built-in pack in order, then mine and my friends’, newest first', async () => {
    const me = await player();
    const friend = await player();
    const stranger = await player();
    await createFriendship(db.prisma, me.id, friend.id);
    const older = await createSticker(db.prisma, { ownerId: me.id }, { createdAt: new Date(1e12) });
    const newer = await createSticker(db.prisma, { ownerId: me.id });
    const friends = await createSticker(db.prisma, { ownerId: friend.id });
    await createSticker(db.prisma, { ownerId: stranger.id });

    const stickers = await list(me.auth);

    expect(stickers.builtIn.map((s) => [s.id, s.key, s.url])).toEqual(
      BUILT_IN_STICKERS.map(({ id, key }) => [id, key, null]),
    );
    expect(stickers.mine.map((s) => s.id)).toEqual([newer.id, older.id]);
    expect(stickers.friends.map((s) => s.id)).toEqual([friends.id]);
  });

  describe('POST /stickers', () => {
    it.each(['png', 'webp', 'gif'] as const)(
      '201: a %s becomes a WebP of at most 512 px, listed as mine',
      async (format) => {
        const me = await player();

        const res = await upload(me.auth, await image(format)).expect(201);

        const sticker = StickerSchema.parse(res.body);
        expect(sticker).toMatchObject({ ownerId: me.id, key: null, animated: false });
        const stored = storage.read(String(sticker.url));
        expect(stored?.contentType).toBe('image/webp');
        expect(await sharp(stored?.data).metadata()).toMatchObject({ width: 512, height: 341 });
        expect((await list(me.auth)).mine).toEqual([sticker]);
      },
    );

    it('400 without a file, 413 over 2 MB, 415 for a JPEG or a non-image', async () => {
      const me = await player();
      const res400 = await http().post('/stickers').set('Authorization', me.auth).expect(400);
      expect(errorCode(res400.body)).toBe('BAD_REQUEST');

      const big = Buffer.concat([await image(), Buffer.alloc(STICKER_MAX_BYTES)]);
      expect(errorCode((await upload(me.auth, big).expect(413)).body)).toBe('PAYLOAD_TOO_LARGE');

      for (const bytes of [await image('jpeg'), Buffer.from('<svg onload="x"/>')]) {
        expect(errorCode((await upload(me.auth, bytes).expect(415)).body)).toBe(
          'UNSUPPORTED_MEDIA_TYPE',
        );
      }
      await expect(db.prisma.sticker.count({ where: { ownerId: me.id } })).resolves.toBe(0);
    });

    it(`409 once a player has ${String(STICKER_QUOTA)} stickers`, async () => {
      const me = await player();
      await db.prisma.sticker.createMany({
        data: Array.from({ length: STICKER_QUOTA }, (_, i) => ({
          ownerId: me.id,
          url: `https://blob.test.example/q${String(i)}.webp`,
        })),
      });
      const res = await upload(me.auth, await image()).expect(409);
      expect(errorCode(res.body)).toBe('STICKER_QUOTA_EXCEEDED');
    });
  });

  describe('POST /stickers/:id/save', () => {
    it("201: copies a friend's sticker into mine, sharing its file", async () => {
      const me = await player();
      const friend = await player();
      await createFriendship(db.prisma, me.id, friend.id);
      const theirs = StickerSchema.parse(
        (await upload(friend.auth, await image()).expect(201)).body,
      );

      const res = await http()
        .post(`/stickers/${theirs.id}/save`)
        .set('Authorization', me.auth)
        .expect(201);

      expect(StickerSchema.parse(res.body)).toMatchObject({ ownerId: me.id, url: theirs.url });
    });

    it("404 for a stranger's sticker, a built-in one, a missing one and a bad id", async () => {
      const me = await player();
      const stranger = await player();
      const theirs = await createSticker(db.prisma, { ownerId: stranger.id });
      for (const id of [theirs.id, BUILT_IN_STICKERS[0].id, randomUUID()]) {
        const res = await http().post(`/stickers/${id}/save`).set('Authorization', me.auth);
        expect(res.status).toBe(404);
      }
      await http().post('/stickers/not-a-uuid/save').set('Authorization', me.auth).expect(400);
    });
  });

  describe('DELETE /stickers/:id', () => {
    it('204: removes mine and its file; a chat message that carried it stays', async () => {
      const me = await player();
      const mine = StickerSchema.parse((await upload(me.auth, await image()).expect(201)).body);
      const room = await createRoom(db.prisma, me.id);
      const message = await createChatMessage(db.prisma, room.id, me.id, {
        body: '',
        stickerId: mine.id,
      });

      await http().delete(`/stickers/${mine.id}`).set('Authorization', me.auth).expect(204);

      expect(storage.read(String(mine.url))).toBeUndefined();
      await expect(
        db.prisma.chatMessage.findUnique({ where: { id: message.id } }),
      ).resolves.toMatchObject({ stickerId: null });
    });

    it("keeps the file while a friend's saved copy shows it", async () => {
      const me = await player();
      const friend = await player();
      await createFriendship(db.prisma, me.id, friend.id);
      const mine = StickerSchema.parse((await upload(me.auth, await image()).expect(201)).body);
      await http().post(`/stickers/${mine.id}/save`).set('Authorization', friend.auth).expect(201);

      await http().delete(`/stickers/${mine.id}`).set('Authorization', me.auth).expect(204);

      expect(storage.read(String(mine.url))).toBeDefined();
    });

    it("404 for someone else's sticker or a built-in one, and nothing is deleted", async () => {
      const me = await player();
      const friend = await player();
      await createFriendship(db.prisma, me.id, friend.id);
      const theirs = await createSticker(db.prisma, { ownerId: friend.id });
      for (const id of [theirs.id, BUILT_IN_STICKERS[0].id]) {
        await http().delete(`/stickers/${id}`).set('Authorization', me.auth).expect(404);
      }
      await expect(db.prisma.sticker.count()).resolves.toBe(BUILT_IN_STICKERS.length + 1);
    });
  });
});
