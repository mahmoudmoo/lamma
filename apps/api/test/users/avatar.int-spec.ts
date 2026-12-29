import { Test } from '@nestjs/testing';
import sharp from 'sharp';
import request from 'supertest';

import {
  AVATAR_MAX_BYTES,
  ApiErrorSchema,
  AvatarUploadResultSchema,
  MeSchema,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { StorageProvider } from '../../src/storage/storage.provider';
import { useTestDatabase } from '../db';
import { createUser } from '../factories';

import type { FakeStorage } from '../../src/storage/fake-storage.provider';
import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

const photo = (format: 'jpeg' | 'png' | 'webp' | 'gif' = 'jpeg') =>
  sharp({ create: { width: 800, height: 600, channels: 3, background: '#C2332B' } })
    .toFormat(format)
    .withExifMerge({ IFD0: { Copyright: 'GPS 30.04N 31.23E' } })
    .toBuffer();

describe('Avatar API (integration)', () => {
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

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  async function player() {
    const user = await createUser(db.prisma, { username: `p${Date.now() % 1e9}` });
    const auth = `Bearer ${app.get(TokenService).signAccessToken(user.id)}`;
    return { user, auth };
  }
  const upload = (auth: string, data: Buffer, filename = 'me.jpg') =>
    http().post('/me/avatar').set('Authorization', auth).attach('file', data, filename);

  describe('POST /me/avatar', () => {
    it.each(['jpeg', 'png', 'webp', 'gif'] as const)(
      '200: a %s becomes a 256 px WebP without EXIF, shown by GET /me',
      async (format) => {
        const { auth } = await player();

        const res = await upload(auth, await photo(format)).expect(200);

        const { avatarUrl } = AvatarUploadResultSchema.parse(res.body);
        const stored = storage.read(avatarUrl);
        expect(stored?.contentType).toBe('image/webp');
        const meta = await sharp(stored?.data).metadata();
        expect(meta).toMatchObject({ format: 'webp', width: 256, height: 256 });
        expect(meta.exif).toBeUndefined();
        const me = await http().get('/me').set('Authorization', auth).expect(200);
        expect(MeSchema.parse(me.body).avatarUrl).toBe(avatarUrl);
      },
    );

    it('replaces the old picture and deletes its file', async () => {
      const { auth } = await player();
      const first = AvatarUploadResultSchema.parse(
        (await upload(auth, await photo()).expect(200)).body,
      );

      const second = AvatarUploadResultSchema.parse(
        (await upload(auth, await photo('png')).expect(200)).body,
      );

      expect(second.avatarUrl).not.toBe(first.avatarUrl);
      expect(storage.read(first.avatarUrl)).toBeUndefined();
      expect(storage.read(second.avatarUrl)).toBeDefined();
    });

    it('413 PAYLOAD_TOO_LARGE over 2 MB, and nothing changes', async () => {
      const { user, auth } = await player();
      const big = Buffer.concat([await photo(), Buffer.alloc(AVATAR_MAX_BYTES)]);

      const res = await upload(auth, big).expect(413);

      expect(errorCode(res.body)).toBe('PAYLOAD_TOO_LARGE');
      const row = await db.prisma.user.findUniqueOrThrow({ where: { id: user.id } });
      expect(row.avatarUrl).toBeNull();
    });

    it('415 UNSUPPORTED_MEDIA_TYPE for a file that only claims to be an image', async () => {
      const { auth } = await player();
      const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>');

      const res = await http()
        .post('/me/avatar')
        .set('Authorization', auth)
        .attach('file', svg, { filename: 'me.png', contentType: 'image/png' })
        .expect(415);

      expect(errorCode(res.body)).toBe('UNSUPPORTED_MEDIA_TYPE');
    });

    it('400 without a file, and for a second file', async () => {
      const { auth } = await player();
      await http().post('/me/avatar').set('Authorization', auth).expect(400);
      const jpeg = await photo();
      await http()
        .post('/me/avatar')
        .set('Authorization', auth)
        .attach('file', jpeg, 'a.jpg')
        .attach('file', jpeg, 'b.jpg')
        .expect(400);
    });

    it('401 without a token', async () => {
      await http()
        .post('/me/avatar')
        .attach('file', await photo(), 'me.jpg')
        .expect(401);
    });

    it('429 RATE_LIMITED past 10 uploads a minute for one player, not for another', async () => {
      const { auth } = await player();
      const jpeg = await photo();
      for (let i = 0; i < 10; i += 1) {
        await upload(auth, jpeg).expect(200);
      }

      const res = await upload(auth, jpeg).expect(429);

      expect(errorCode(res.body)).toBe('RATE_LIMITED');
      const other = await player();
      await upload(other.auth, jpeg).expect(200);
    });
  });

  describe('DELETE /me/avatar', () => {
    it('204: back to no picture, file deleted, and again is still 204', async () => {
      const { auth } = await player();
      const { avatarUrl } = AvatarUploadResultSchema.parse(
        (await upload(auth, await photo()).expect(200)).body,
      );

      await http().delete('/me/avatar').set('Authorization', auth).expect(204);

      expect(storage.read(avatarUrl)).toBeUndefined();
      const me = await http().get('/me').set('Authorization', auth).expect(200);
      expect(MeSchema.parse(me.body).avatarUrl).toBeNull();
      await http().delete('/me/avatar').set('Authorization', auth).expect(204);
    });

    it('401 without a token', async () => {
      await http().delete('/me/avatar').expect(401);
    });
  });
});
