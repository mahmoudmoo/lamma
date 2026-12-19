import { HttpException, NotFoundException } from '@nestjs/common';

import { CHAT_HISTORY_PAGE_SIZE, CHAT_RATE_LIMIT, STICKER_RATE_LIMIT } from '@lamma/shared';

import { StickerSendLimiter } from '../stickers/sticker-send.limiter';
import { ChatLimiter } from './chat.limiter';
import { ChatService } from './chat.service';

import type { StickersService } from '../stickers/stickers.service';
import type { ChatRecord, ChatRepository } from './chat.repository';

const ME = '11111111-1111-4111-8111-111111111111';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const BEFORE = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const AT = new Date('2026-12-18T18:00:00.000Z');

function record(n: number): ChatRecord {
  return {
    id: `0000000${n % 10}-0000-4000-8000-${String(n).padStart(12, '0')}`,
    roomId: ROOM,
    userId: ME,
    body: `m${n}`,
    sticker: null,
    createdAt: new Date(AT.getTime() + n),
  };
}

const STICKER = {
  id: '1a3a0000-0000-4000-8000-000000000105',
  key: 'with',
  url: null,
  animated: false,
};

function setup() {
  const repository = {
    isMember: jest.fn().mockResolvedValue(true),
    create: jest.fn((roomId: string, userId: string, body: string) =>
      Promise.resolve({ ...record(1), roomId, userId, body }),
    ),
    createSticker: jest.fn((roomId: string, userId: string) =>
      Promise.resolve({ ...record(2), roomId, userId, body: '', sticker: STICKER }),
    ),
    createdAtOf: jest.fn().mockResolvedValue(AT),
    newest: jest.fn().mockResolvedValue([]),
  };
  const stickers = { visible: jest.fn().mockResolvedValue({ ...STICKER, ownerId: null }) };
  let now = 0;
  const limiter = new ChatLimiter(() => now);
  const stickerLimiter = new StickerSendLimiter(() => now);
  const service = new ChatService(
    repository as unknown as ChatRepository,
    limiter,
    stickers as unknown as StickersService,
    stickerLimiter,
  );
  return { repository, stickers, service, tick: (ms: number) => (now += ms) };
}

describe('ChatService', () => {
  it('stores a message from a member and returns it with an ISO time', async () => {
    const { repository, service } = setup();
    await expect(service.send(ME, ROOM, 'يلا')).resolves.toEqual({
      ...record(1),
      body: 'يلا',
      stickerSent: false,
      createdAt: '2026-12-18T18:00:00.001Z',
    });
    expect(repository.isMember).toHaveBeenCalledWith(ROOM, ME);
    expect(repository.create).toHaveBeenCalledWith(ROOM, ME, 'يلا');
  });

  it("answers a stranger as if the room didn't exist", async () => {
    const { repository, service } = setup();
    repository.isMember.mockResolvedValue(false);

    await expect(service.send(ME, ROOM, 'hi')).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.history(ME, ROOM)).rejects.toBeInstanceOf(NotFoundException);
    expect(repository.create).not.toHaveBeenCalled();
    expect(repository.newest).not.toHaveBeenCalled();
  });

  it('refuses the 11th message in 10 s before touching the database, then lets the player back in', async () => {
    const { repository, service, tick } = setup();
    for (let i = 0; i < CHAT_RATE_LIMIT; i++) {
      await service.send(ME, ROOM, `m${i}`);
    }

    const refused = service.send(ME, ROOM, 'too many');
    await expect(refused).rejects.toBeInstanceOf(HttpException);
    await expect(service.send(ME, ROOM, 'again')).rejects.toMatchObject({
      status: 429,
      response: { code: 'RATE_LIMITED' },
    });
    expect(repository.isMember).toHaveBeenCalledTimes(CHAT_RATE_LIMIT);

    tick(10_001);
    await expect(service.send(ME, ROOM, 'later')).resolves.toMatchObject({ body: 'later' });
  });

  it('returns the latest page oldest first and says whether an older one exists', async () => {
    const { repository, service } = setup();
    const rows = Array.from({ length: CHAT_HISTORY_PAGE_SIZE + 1 }, (_, i) => record(60 - i));
    repository.newest.mockResolvedValueOnce(rows).mockResolvedValueOnce(rows.slice(0, 3));

    const full = await service.history(ME, ROOM);
    expect(full.hasMore).toBe(true);
    expect(full.messages).toHaveLength(CHAT_HISTORY_PAGE_SIZE);
    expect(full.messages[0]?.body).toBe('m11');
    expect(full.messages.at(-1)?.body).toBe('m60');
    expect(repository.newest).toHaveBeenCalledWith(ROOM, CHAT_HISTORY_PAGE_SIZE + 1, undefined);

    const last = await service.history(ME, ROOM, BEFORE);
    expect(last).toMatchObject({ hasMore: false });
    expect(last.messages.map((m) => m.body)).toEqual(['m58', 'm59', 'm60']);
    expect(repository.createdAtOf).toHaveBeenCalledWith(ROOM, BEFORE);
    expect(repository.newest).toHaveBeenLastCalledWith(ROOM, CHAT_HISTORY_PAGE_SIZE + 1, {
      id: BEFORE,
      createdAt: AT,
    });
  });

  it("refuses a cursor that isn't one of the room's messages", async () => {
    const { repository, service } = setup();
    repository.createdAtOf.mockResolvedValue(null);

    await expect(service.history(ME, ROOM, BEFORE)).rejects.toMatchObject({
      response: { code: 'NOT_FOUND', message: 'Message not found' },
    });
    expect(repository.newest).not.toHaveBeenCalled();
  });

  describe('stickers (LAM-65)', () => {
    it('stores a sticker a member can see as a chat message', async () => {
      const { repository, stickers, service } = setup();
      await expect(service.sendSticker(ME, ROOM, STICKER.id)).resolves.toEqual({
        ...record(2),
        body: '',
        sticker: STICKER,
        stickerSent: true,
        createdAt: '2026-12-18T18:00:00.002Z',
      });
      expect(repository.isMember).toHaveBeenCalledWith(ROOM, ME);
      expect(stickers.visible).toHaveBeenCalledWith(ME, STICKER.id);
      expect(repository.createSticker).toHaveBeenCalledWith(ROOM, ME, STICKER.id);
    });

    it('refuses a sticker the player cannot see, and strangers', async () => {
      const { repository, stickers, service } = setup();
      stickers.visible.mockResolvedValueOnce(null);
      await expect(service.sendSticker(ME, ROOM, STICKER.id)).rejects.toBeInstanceOf(
        NotFoundException,
      );
      repository.isMember.mockResolvedValue(false);
      await expect(service.sendSticker(ME, ROOM, STICKER.id)).rejects.toBeInstanceOf(
        NotFoundException,
      );
      expect(repository.createSticker).not.toHaveBeenCalled();
    });

    it('allows 5 stickers in 10 s, then 429 until the window moves on', async () => {
      const { service, tick } = setup();
      for (let i = 0; i < STICKER_RATE_LIMIT; i++) {
        await service.sendSticker(ME, ROOM, STICKER.id);
      }
      await expect(service.sendSticker(ME, ROOM, STICKER.id)).rejects.toBeInstanceOf(HttpException);
      tick(10_000);
      await expect(service.sendSticker(ME, ROOM, STICKER.id)).resolves.toMatchObject({
        stickerSent: true,
      });
    });

    it('reads an empty body without a sticker as a deleted sticker', async () => {
      const { repository, service } = setup();
      repository.newest.mockResolvedValue([{ ...record(3), body: '', sticker: null }]);
      const page = await service.history(ME, ROOM);
      expect(page.messages[0]).toMatchObject({ sticker: null, stickerSent: true });
    });
  });
});
