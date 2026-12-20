import { z } from 'zod';

/** Standards §10: at most this many chat messages per player in {@link CHAT_RATE_WINDOW_MS}. */
export const CHAT_RATE_LIMIT = 10;
export const CHAT_RATE_WINDOW_MS = 10_000;
/** Longest message body, after trimming. */
export const CHAT_MAX_LENGTH = 300;
/** Messages per `chat:history` page. */
export const CHAT_HISTORY_PAGE_SIZE = 50;

/**
 * Chat travels on the `/rooms` namespace (LAM-63). Unlike the lobby events, every chat event names
 * its room: a player can still read a room's chat while the match screen is up.
 */
export const ChatClientEvent = {
  /** `{ roomId, body }`: a member says something; answered with the stored message. */
  SEND: 'chat:send',
  /** `{ roomId, before? }`: the 50 messages before `before` (a message id), or the latest 50. */
  HISTORY: 'chat:history',
} as const;

export const ChatServerEvent = {
  /** {@link ChatMessage}, to every member subscribed to the room, the sender included. */
  MESSAGE: 'chat:message',
} as const;

/** Plain text: the app never renders markup and never opens links by itself. */
export const ChatBodySchema = z.string().trim().min(1).max(CHAT_MAX_LENGTH);

export const ChatSendPayloadSchema = z.object({ roomId: z.uuid(), body: ChatBodySchema });
export type ChatSendPayload = z.infer<typeof ChatSendPayloadSchema>;

export const ChatHistoryPayloadSchema = z.object({
  roomId: z.uuid(),
  before: z.uuid().optional(),
});
export type ChatHistoryPayload = z.infer<typeof ChatHistoryPayloadSchema>;

/** The sticker a chat message carries (LAM-65); null once its owner deleted it. */
export const ChatStickerSchema = z.object({
  id: z.uuid(),
  key: z.string().nullable(),
  url: z.string().nullable(),
  animated: z.boolean(),
});
export type ChatSticker = z.infer<typeof ChatStickerSchema>;

/**
 * A text line (`body`, `sticker` null) or a sticker (`body` empty). `stickerSent` says a sticker
 * was sent, so a message whose sticker was deleted since shows as "sticker removed".
 */
export const ChatMessageSchema = z.object({
  id: z.uuid(),
  roomId: z.uuid(),
  userId: z.uuid(),
  body: z.string(),
  sticker: ChatStickerSchema.nullable(),
  stickerSent: z.boolean(),
  createdAt: z.iso.datetime(),
});
export type ChatMessage = z.infer<typeof ChatMessageSchema>;

const ChatErrorSchema = z.object({
  ok: z.literal(false),
  error: z.object({ code: z.string(), message: z.string() }),
});

export const ChatSendAckSchema = z.discriminatedUnion('ok', [
  z.object({ ok: z.literal(true), message: ChatMessageSchema }),
  ChatErrorSchema,
]);
export type ChatSendAck = z.infer<typeof ChatSendAckSchema>;

/** Oldest first; `hasMore` says an older page exists (ask again with the first message's id). */
export const ChatHistoryAckSchema = z.discriminatedUnion('ok', [
  z.object({ ok: z.literal(true), messages: z.array(ChatMessageSchema), hasMore: z.boolean() }),
  ChatErrorSchema,
]);
export type ChatHistoryAck = z.infer<typeof ChatHistoryAckSchema>;
