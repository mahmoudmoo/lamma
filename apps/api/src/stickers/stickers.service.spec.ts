import {
  BadRequestException,
  ConflictException,
  HttpException,
  NotFoundException,
  PayloadTooLargeException,
  UnsupportedMediaTypeException,
} from '@nestjs/common';
import sharp from 'sharp';

import { STICKER_MAX_BYTES, STICKER_QUOTA } from '@lamma/shared';

import { FakeStorage } from '../storage/fake-storage.provider';
import { StickerUploadLimiter } from './sticker-upload.limiter';
import { StickersService } from './stickers.service';

import type { StickerRecord, StickersRepository } from './stickers.repository';

const ME = '11111111-1111-4111-8111-111111111111';
const FRIEND = '22222222-2222-4222-8222-222222222222';
const STRANGER = '33333333-3333-4333-8333-333333333333';

const BUILT_IN: StickerRecord = {
  id: '1a3a0000-0000-4000-8000-000000000101',
  key: 'sahbak-baak',
  url: null,
  animated: false,
  ownerId: null,
};

function custom(id: string, ownerId: string, url = `https://blob.fake/${id}.webp`): StickerRecord {
  return { id, key: null, url, animated: false, ownerId };
}

function setup() {
  const rows = new Map<string, StickerRecord>([[BUILT_IN.id, BUILT_IN]]);
  let n = 0;
  const repository = {
    builtIn: jest.fn(() => Promise.resolve([BUILT_IN])),
    ownedBy: jest.fn((ids: string[]) =>
      Promise.resolve(
        [...rows.values()].filter((r) => r.ownerId !== null && ids.includes(r.ownerId)),
      ),
    ),
    friendIds: jest.fn((userId: string) => Promise.resolve(userId === ME ? [FRIEND] : [])),
    find: jest.fn((id: string) => Promise.resolve(rows.get(id) ?? null)),
    countOwned: jest.fn((ownerId: string) =>
      Promise.resolve([...rows.values()].filter((r) => r.ownerId === ownerId).length),
    ),
    create: jest.fn((ownerId: string, url: string, animated: boolean) => {
      const row = {
        ...custom(`00000000-0000-4000-8000-${String(++n).padStart(12, '0')}`, ownerId, url),
        animated,
      };
      rows.set(row.id, row);
      return Promise.resolve(row);
    }),
    deleteOwned: jest.fn((ownerId: string, id: string) => {
      const row = rows.get(id);
      if (row?.ownerId !== ownerId) return Promise.resolve(null);
      rows.delete(id);
      return Promise.resolve(row);
    }),
    urlInUse: jest.fn((url: string) =>
      Promise.resolve([...rows.values()].some((r) => r.url === url)),
    ),
  };
  const storage = new FakeStorage();
  let now = 0;
  const service = new StickersService(
    repository as unknown as StickersRepository,
    storage,
    new StickerUploadLimiter(10, () => now),
  );
  return { rows, repository, storage, service, tick: (ms: number) => (now += ms) };
}

const png = () =>
  sharp({ create: { width: 64, height: 64, channels: 4, background: '#E2A33B' } })
    .png()
    .toBuffer();

describe('StickersService', () => {
  it('lists the built-in pack, mine and my friends', async () => {
    const { rows, service } = setup();
    const mine = custom('00000000-0000-4000-8000-0000000000aa', ME);
    const friends = custom('00000000-0000-4000-8000-0000000000bb', FRIEND);
    const strangers = custom('00000000-0000-4000-8000-0000000000cc', STRANGER);
    for (const row of [mine, friends, strangers]) rows.set(row.id, row);
    await expect(service.list(ME)).resolves.toEqual({
      builtIn: [BUILT_IN],
      mine: [mine],
      friends: [friends],
    });
  });

  it('sees built-in, own and friends stickers only', async () => {
    const { rows, service } = setup();
    const friends = custom('00000000-0000-4000-8000-0000000000bb', FRIEND);
    const strangers = custom('00000000-0000-4000-8000-0000000000cc', STRANGER);
    const orphan = { ...custom('00000000-0000-4000-8000-0000000000dd', ME), ownerId: null };
    for (const row of [friends, strangers, orphan]) rows.set(row.id, row);
    await expect(service.visible(ME, BUILT_IN.id)).resolves.toEqual(BUILT_IN);
    await expect(service.visible(ME, friends.id)).resolves.toEqual(friends);
    await expect(service.visible(ME, strangers.id)).resolves.toBeNull();
    await expect(service.visible(ME, orphan.id)).resolves.toBeNull();
    await expect(service.visible(ME, '00000000-0000-4000-8000-0000000000ee')).resolves.toBeNull();
  });

  it('stores an upload as WebP under the player', async () => {
    const { storage, service } = setup();
    const sticker = await service.upload(ME, await png());
    expect(sticker).toMatchObject({ ownerId: ME, key: null, animated: false });
    expect(sticker.url).toMatch(new RegExp(`/stickers/${ME}/[0-9a-f-]+\\.webp$`));
    expect(storage.read(String(sticker.url))?.contentType).toBe('image/webp');
  });

  it('refuses an empty, oversized, or non-image upload', async () => {
    const { service } = setup();
    await expect(service.upload(ME, undefined)).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.upload(ME, Buffer.alloc(STICKER_MAX_BYTES + 1))).rejects.toBeInstanceOf(
      PayloadTooLargeException,
    );
    await expect(service.upload(ME, Buffer.from('not an image'))).rejects.toBeInstanceOf(
      UnsupportedMediaTypeException,
    );
    const broken = Buffer.concat([(await png()).subarray(0, 40), Buffer.alloc(40)]);
    await expect(service.upload(ME, broken)).rejects.toBeInstanceOf(UnsupportedMediaTypeException);
  });

  it('keeps 50 stickers at most, uploaded or saved', async () => {
    const { rows, service } = setup();
    for (let i = 0; i < STICKER_QUOTA; i++) {
      const row = custom(`00000000-0000-4000-8001-${String(i).padStart(12, '0')}`, ME);
      rows.set(row.id, row);
    }
    await expect(service.upload(ME, await png())).rejects.toBeInstanceOf(ConflictException);
    const friends = custom('00000000-0000-4000-8000-0000000000bb', FRIEND);
    rows.set(friends.id, friends);
    await expect(service.save(ME, friends.id)).rejects.toBeInstanceOf(ConflictException);
  });

  it('allows 10 uploads a minute', async () => {
    const { service, tick } = setup();
    for (let i = 0; i < 10; i++) {
      await expect(service.upload(ME, undefined)).rejects.toBeInstanceOf(BadRequestException);
    }
    await expect(service.upload(ME, undefined)).rejects.toBeInstanceOf(HttpException);
    tick(60_000);
    await expect(service.upload(ME, undefined)).rejects.toBeInstanceOf(BadRequestException);
  });

  it("saves a copy of a friend's sticker, not a built-in or a stranger's", async () => {
    const { rows, service } = setup();
    const friends = custom('00000000-0000-4000-8000-0000000000bb', FRIEND);
    const strangers = custom('00000000-0000-4000-8000-0000000000cc', STRANGER);
    for (const row of [friends, strangers]) rows.set(row.id, row);
    await expect(service.save(ME, friends.id)).resolves.toMatchObject({
      ownerId: ME,
      url: friends.url,
    });
    await expect(service.save(ME, BUILT_IN.id)).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.save(ME, strangers.id)).rejects.toBeInstanceOf(NotFoundException);
  });

  it("deletes my sticker and its file once no copy shows it; others' are not found", async () => {
    const { rows, storage, service } = setup();
    const mine = await service.upload(ME, await png());
    const copy = await service.save(FRIEND, mine.id).catch(() => null);
    expect(copy).toBeNull(); // FRIEND has no friends in this setup, so can't see it.
    const shared = { ...custom('00000000-0000-4000-8000-0000000000ff', FRIEND, String(mine.url)) };
    rows.set(shared.id, shared);

    await expect(service.remove(FRIEND, mine.id)).rejects.toBeInstanceOf(NotFoundException);
    await service.remove(ME, mine.id);
    expect(storage.read(String(mine.url))).toBeDefined();
    await service.remove(FRIEND, shared.id);
    expect(storage.read(String(mine.url))).toBeUndefined();
    await expect(service.remove(ME, BUILT_IN.id)).rejects.toBeInstanceOf(NotFoundException);
  });
});
