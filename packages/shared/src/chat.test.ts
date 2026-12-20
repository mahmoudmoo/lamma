import {
  CHAT_MAX_LENGTH,
  ChatClientEvent,
  ChatHistoryAckSchema,
  ChatHistoryPayloadSchema,
  ChatSendAckSchema,
  ChatSendPayloadSchema,
  ChatServerEvent,
} from './chat';

const ROOM = '00000000-0000-4000-8000-000000000001';
const USER = '00000000-0000-4000-8000-000000000002';
const MESSAGE = {
  id: '00000000-0000-4000-8000-000000000003',
  roomId: ROOM,
  userId: USER,
  body: 'يلا بسرعة',
  sticker: null,
  stickerSent: false,
  createdAt: '2026-12-18T18:00:00.000Z',
};

describe('chat contract', () => {
  it('names its events', () => {
    expect(ChatClientEvent).toEqual({ SEND: 'chat:send', HISTORY: 'chat:history' });
    expect(ChatServerEvent).toEqual({ MESSAGE: 'chat:message' });
  });

  it('trims a body and keeps it between 1 and 300 characters', () => {
    expect(ChatSendPayloadSchema.parse({ roomId: ROOM, body: '  لعبة حلوة \n' })).toEqual({
      roomId: ROOM,
      body: 'لعبة حلوة',
    });
    const longest = 'x'.repeat(CHAT_MAX_LENGTH);
    expect(ChatSendPayloadSchema.parse({ roomId: ROOM, body: ` ${longest} ` }).body).toBe(longest);
    expect(ChatSendPayloadSchema.safeParse({ roomId: ROOM, body: '   ' }).success).toBe(false);
    expect(ChatSendPayloadSchema.safeParse({ roomId: ROOM, body: `${longest}x` }).success).toBe(
      false,
    );
    expect(ChatSendPayloadSchema.safeParse({ roomId: 'nope', body: 'hi' }).success).toBe(false);
    expect(ChatSendPayloadSchema.safeParse({ roomId: ROOM, body: 7 }).success).toBe(false);
  });

  it('pages history by a message id', () => {
    expect(ChatHistoryPayloadSchema.parse({ roomId: ROOM })).toEqual({ roomId: ROOM });
    expect(ChatHistoryPayloadSchema.parse({ roomId: ROOM, before: MESSAGE.id }).before).toBe(
      MESSAGE.id,
    );
    expect(ChatHistoryPayloadSchema.safeParse({ roomId: ROOM, before: 'x' }).success).toBe(false);
  });

  it('acks with the stored message, a page, or an error', () => {
    expect(ChatSendAckSchema.parse({ ok: true, message: MESSAGE })).toEqual({
      ok: true,
      message: MESSAGE,
    });
    expect(
      ChatHistoryAckSchema.parse({ ok: true, messages: [MESSAGE], hasMore: false }),
    ).toMatchObject({ ok: true, hasMore: false });
    const refused = { ok: false, error: { code: 'RATE_LIMITED', message: 'Slow down' } };
    expect(ChatSendAckSchema.parse(refused)).toEqual(refused);
    expect(ChatHistoryAckSchema.parse(refused)).toEqual(refused);
    expect(ChatSendAckSchema.safeParse({ ok: true }).success).toBe(false);
  });
});
