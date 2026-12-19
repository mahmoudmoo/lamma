import { z } from 'zod';

import { ChatMessageSchema } from './chat';

/** Largest sticker upload the API accepts (Standards §10: 2 MB); bigger files get 413. */
export const STICKER_MAX_BYTES = 2 * 1024 * 1024;

/** Longest side of the WebP the API stores; smaller images keep their size. */
export const STICKER_MAX_SIZE_PX = 512;

/** Custom stickers one player may own (uploaded or saved from the chat). */
export const STICKER_QUOTA = 50;

/** Standards §10: at most this many stickers per player in {@link STICKER_RATE_WINDOW_MS}. */
export const STICKER_RATE_LIMIT = 5;
export const STICKER_RATE_WINDOW_MS = 10_000;

/** Formats the API accepts, checked by the file's first bytes. A GIF keeps its animation. */
export const STICKER_CONTENT_TYPES = ['image/png', 'image/webp', 'image/gif'] as const;
export type StickerContentType = (typeof STICKER_CONTENT_TYPES)[number];

/** The multipart field of `POST /stickers`. */
export const STICKER_FIELD = 'file';

/** The built-in pack ("قفشات لمّة"), shipped as artwork inside the app. */
export const BUILT_IN_PACK_KEY = 'lamma';

/**
 * The built-in stickers with their fixed ids (the migration inserts the same rows), in the order
 * the app shows them. Each `key` names its artwork in the app; none has a URL.
 */
export const BUILT_IN_STICKERS = [
  { id: '1a3a0000-0000-4000-8000-000000000101', key: 'sahbak-baak' },
  { id: '1a3a0000-0000-4000-8000-000000000102', key: 'el-tarneeb-fein' },
  { id: '1a3a0000-0000-4000-8000-000000000103', key: 'dash-ya-moallem' },
  { id: '1a3a0000-0000-4000-8000-000000000104', key: 'eh-el-leab-dah' },
  { id: '1a3a0000-0000-4000-8000-000000000105', key: 'with' },
  { id: '1a3a0000-0000-4000-8000-000000000106', key: 'over-wala-under' },
  { id: '1a3a0000-0000-4000-8000-000000000107', key: 'mestanni-eh' },
  { id: '1a3a0000-0000-4000-8000-000000000108', key: 'khallik-gamed' },
  { id: '1a3a0000-0000-4000-8000-000000000109', key: 'yalla-besoraa' },
  { id: '1a3a0000-0000-4000-8000-000000000110', key: 'laaba-helwa' },
  { id: '1a3a0000-0000-4000-8000-000000000111', key: 'maalesh' },
  { id: '1a3a0000-0000-4000-8000-000000000112', key: 'kasbaneen' },
  { id: '1a3a0000-0000-4000-8000-000000000113', key: 'hazz-wehesh' },
  { id: '1a3a0000-0000-4000-8000-000000000114', key: 'akhadtaha' },
  { id: '1a3a0000-0000-4000-8000-000000000115', key: 'sabrak-alayya' },
  { id: '1a3a0000-0000-4000-8000-000000000116', key: 'el-kotsheena' },
] as const;

/**
 * A sticker a player can see: built-in (`key`, no `url`), their own, or a friend's (`url` to the
 * stored WebP, `ownerId`).
 */
export const StickerSchema = z.object({
  id: z.uuid(),
  key: z.string().nullable(),
  url: z.string().nullable(),
  animated: z.boolean(),
  ownerId: z.uuid().nullable(),
});
export type Sticker = z.infer<typeof StickerSchema>;

/** `GET /stickers`: the built-in pack, mine (newest first), my friends' (newest first). */
export const StickerListSchema = z.object({
  builtIn: z.array(StickerSchema),
  mine: z.array(StickerSchema),
  friends: z.array(StickerSchema),
});
export type StickerList = z.infer<typeof StickerListSchema>;

export const StickerIdParamSchema = z.object({ id: z.uuid() });

/**
 * Stickers travel on the `/rooms` namespace (LAM-65), like chat: a sticker sent at the table is
 * also a chat message, so it shows in the chat and its history.
 */
export const StickerClientEvent = {
  /** `{ roomId, stickerId }`: answered with the stored chat message. */
  SEND: 'sticker:send',
} as const;

export const StickerServerEvent = {
  /** {@link StickerShown}, to every member following the room, the sender included. */
  SHOWN: 'sticker:shown',
} as const;

export const StickerSendPayloadSchema = z.object({ roomId: z.uuid(), stickerId: z.uuid() });
export type StickerSendPayload = z.infer<typeof StickerSendPayloadSchema>;

/** A sticker to pop over its sender's seat. `chat:message` carries the same sticker too. */
export const StickerShownSchema = z.object({
  roomId: z.uuid(),
  userId: z.uuid(),
  stickerId: z.uuid(),
  key: z.string().nullable(),
  url: z.string().nullable(),
});
export type StickerShown = z.infer<typeof StickerShownSchema>;

export const StickerSendAckSchema = z.discriminatedUnion('ok', [
  z.object({ ok: z.literal(true), message: ChatMessageSchema }),
  z.object({ ok: z.literal(false), error: z.object({ code: z.string(), message: z.string() }) }),
]);
export type StickerSendAck = z.infer<typeof StickerSendAckSchema>;
