import {
  BUILT_IN_STICKERS,
  STICKER_QUOTA,
  STICKER_RATE_LIMIT,
  StickerClientEvent,
  StickerListSchema,
  StickerSendAckSchema,
  StickerSendPayloadSchema,
  StickerServerEvent,
  StickerShownSchema,
} from './stickers';

const ROOM = '00000000-0000-4000-8000-000000000001';
const USER = '00000000-0000-4000-8000-000000000002';
const WITH = BUILT_IN_STICKERS[4];

describe('stickers contract', () => {
  it('names its events and limits', () => {
    expect(StickerClientEvent).toEqual({ SEND: 'sticker:send' });
    expect(StickerServerEvent).toEqual({ SHOWN: 'sticker:shown' });
    expect(STICKER_QUOTA).toBe(50);
    expect(STICKER_RATE_LIMIT).toBe(5);
  });

  it('has 16 built-in stickers with distinct ids and keys', () => {
    expect(BUILT_IN_STICKERS).toHaveLength(16);
    expect(new Set(BUILT_IN_STICKERS.map((s) => s.id)).size).toBe(16);
    expect(new Set(BUILT_IN_STICKERS.map((s) => s.key)).size).toBe(16);
    expect(WITH.key).toBe('with');
  });

  it('validates a send', () => {
    expect(StickerSendPayloadSchema.parse({ roomId: ROOM, stickerId: WITH.id })).toEqual({
      roomId: ROOM,
      stickerId: WITH.id,
    });
    expect(StickerSendPayloadSchema.safeParse({ roomId: ROOM, stickerId: 'with' }).success).toBe(
      false,
    );
  });

  it('reads the list, a shown sticker and the ack', () => {
    const builtIn = { id: WITH.id, key: WITH.key, url: null, animated: false, ownerId: null };
    const mine = {
      id: '00000000-0000-4000-8000-000000000003',
      key: null,
      url: 'https://blob.example/s.webp',
      animated: true,
      ownerId: USER,
    };
    expect(StickerListSchema.parse({ builtIn: [builtIn], mine: [mine], friends: [] })).toEqual({
      builtIn: [builtIn],
      mine: [mine],
      friends: [],
    });
    expect(
      StickerShownSchema.parse({
        roomId: ROOM,
        userId: USER,
        stickerId: WITH.id,
        key: 'with',
        url: null,
      }),
    ).toMatchObject({ key: 'with' });
    const message = {
      id: '00000000-0000-4000-8000-000000000004',
      roomId: ROOM,
      userId: USER,
      body: '',
      sticker: { id: WITH.id, key: 'with', url: null, animated: false },
      stickerSent: true,
      createdAt: '2026-12-18T18:00:00.000Z',
    };
    expect(StickerSendAckSchema.parse({ ok: true, message })).toEqual({ ok: true, message });
    expect(
      StickerSendAckSchema.parse({ ok: false, error: { code: 'RATE_LIMITED', message: 'slow' } }),
    ).toMatchObject({ ok: false });
  });
});
