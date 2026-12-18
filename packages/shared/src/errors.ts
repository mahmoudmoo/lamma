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
  /** 409 on `POST /auth/google`: the email's account is already linked to another Google account. */
  GOOGLE_ACCOUNT_CONFLICT: 'GOOGLE_ACCOUNT_CONFLICT',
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
