import { z } from 'zod';

/**
 * Stable machine-readable error codes. Clients branch on `code`, never on `message`, so messages
 * can change (or be localized) without breaking anyone. Feature issues add their own codes here.
 */
export const ErrorCode = {
  BAD_REQUEST: 'BAD_REQUEST',
  VALIDATION_ERROR: 'VALIDATION_ERROR',
  UNAUTHORIZED: 'UNAUTHORIZED',
  FORBIDDEN: 'FORBIDDEN',
  NOT_FOUND: 'NOT_FOUND',
  CONFLICT: 'CONFLICT',
  /** 409 on register: an account with this email already exists. */
  EMAIL_TAKEN: 'EMAIL_TAKEN',
  /** 401 on login: wrong email or password (deliberately the same for both). */
  INVALID_CREDENTIALS: 'INVALID_CREDENTIALS',
  /** 401 on refresh: the refresh token is unknown, expired, revoked or was reused. Sign in again. */
  SESSION_EXPIRED: 'SESSION_EXPIRED',
  /** 409 on `PUT /me/profile`: another player already has this username (case-insensitive). */
  USERNAME_TAKEN: 'USERNAME_TAKEN',
  /** 429 on `PUT /me/profile`: the username was already changed within the last 30 days. */
  USERNAME_COOLDOWN: 'USERNAME_COOLDOWN',
  /** 401 on `POST /auth/google`: the ID token failed verification (signature, `aud`, `iss`, expiry). */
  GOOGLE_TOKEN_INVALID: 'GOOGLE_TOKEN_INVALID',
  /** 403 on `POST /auth/google`: Google has not verified the account's email. */
  GOOGLE_EMAIL_UNVERIFIED: 'GOOGLE_EMAIL_UNVERIFIED',
  /** 503 on `POST /auth/google`: this deployment has no Google client ids configured. */
  GOOGLE_SIGN_IN_DISABLED: 'GOOGLE_SIGN_IN_DISABLED',
  /** 503 on `POST /rooms/:id/voice-token`: this deployment has no voice server (LiveKit) configured. */
  VOICE_NOT_CONFIGURED: 'VOICE_NOT_CONFIGURED',
  /** 409 on `POST /auth/google`: the email's account is already linked to another Google account. */
  GOOGLE_ACCOUNT_CONFLICT: 'GOOGLE_ACCOUNT_CONFLICT',
  /** 400 on `POST /friend-requests`: a player cannot befriend themselves. */
  CANNOT_BEFRIEND_SELF: 'CANNOT_BEFRIEND_SELF',
  /** 409 on `POST /friend-requests`: the two players are already friends. */
  ALREADY_FRIENDS: 'ALREADY_FRIENDS',
  /** 409 on `POST /friend-requests`: the caller already has a pending request to this player. */
  REQUEST_EXISTS: 'REQUEST_EXISTS',
  /** 409 on `POST /friend-requests`: too many pending outgoing requests; cancel some first. */
  TOO_MANY_PENDING_REQUESTS: 'TOO_MANY_PENDING_REQUESTS',
  /** 409: the player already sits in another open room (lobby or match). Leave it first. */
  ALREADY_IN_ROOM: 'ALREADY_IN_ROOM',
  /** 409 on join: every seat holds a player. */
  ROOM_FULL: 'ROOM_FULL',
  /** 409: the room's match already started (or the room closed); the lobby can't change. */
  ROOM_STARTED: 'ROOM_STARTED',
  /** 403: only the room's host may do this. */
  NOT_HOST: 'NOT_HOST',
  /** 409 on sit / add bot: the seat is not empty. */
  SEAT_TAKEN: 'SEAT_TAKEN',
  /** 403 on invite: you can only invite your friends. */
  NOT_FRIENDS: 'NOT_FRIENDS',
  /** 409 on start: a player has not pressed Ready yet. */
  PLAYERS_NOT_READY: 'PLAYERS_NOT_READY',
  /**
   * 409 on opening, joining or reading a room, and on match details: this app has no table for that
   * game (see `SUPPORTED_GAMES_HEADER`). The player has to update it.
   */
  APP_UPDATE_REQUIRED: 'APP_UPDATE_REQUIRED',
  /** 413: the upload is bigger than allowed (avatars: 2 MB). */
  PAYLOAD_TOO_LARGE: 'PAYLOAD_TOO_LARGE',
  /** 415: the upload is not a format the API accepts (avatars: JPEG, PNG, WebP or GIF). */
  UNSUPPORTED_MEDIA_TYPE: 'UNSUPPORTED_MEDIA_TYPE',
  /** 409 on `POST /stickers`: the player already owns 50 custom stickers; delete some first. */
  STICKER_QUOTA_EXCEEDED: 'STICKER_QUOTA_EXCEEDED',
  /** 409 on `POST /shop/looks/:lookId`: the player has fewer coins than the look costs. */
  NOT_ENOUGH_COINS: 'NOT_ENOUGH_COINS',
  /** 429: the caller exceeded a rate limit; retry later. */
  RATE_LIMITED: 'RATE_LIMITED',
  /** 5xx: masked server error; the details are only in the server logs (see `requestId`). */
  INTERNAL_ERROR: 'INTERNAL_ERROR',
} as const;

export type ErrorCode = (typeof ErrorCode)[keyof typeof ErrorCode];

/**
 * Every non-2xx API response has this shape. `requestId` lets support match a user-reported
 * error to server logs without exposing internals.
 */
export const ApiErrorSchema = z.object({
  error: z.object({
    code: z.string().min(1),
    message: z.string(),
    requestId: z.string().min(1),
    details: z.array(z.object({ path: z.string(), message: z.string() })).optional(),
  }),
});

export type ApiError = z.infer<typeof ApiErrorSchema>;
