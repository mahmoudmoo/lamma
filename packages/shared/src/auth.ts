import { z } from 'zod';

/**
 * Password policy (Standards §10): 8–72 characters. The upper bound caps the work an attacker can
 * force on argon2 with a megabyte-long "password" (hashing DoS); 72 matches common password
 * managers' defaults and the limit users know from bcrypt-era sites.
 */
export const PASSWORD_MIN_LENGTH = 8;
export const PASSWORD_MAX_LENGTH = 72;

/**
 * Emails are trimmed and lower-cased before they reach the API's logic, so " A@B.com" and
 * "a@b.com" are one account (the column is `citext` as a second line of defence).
 */
export const EmailSchema = z.string().trim().toLowerCase().max(254).pipe(z.email());

export const PasswordSchema = z.string().min(PASSWORD_MIN_LENGTH).max(PASSWORD_MAX_LENGTH);

/** `POST /auth/register` body. */
export const RegisterBodySchema = z.object({
  email: EmailSchema,
  password: PasswordSchema,
});
export type RegisterBody = z.infer<typeof RegisterBodySchema>;

/**
 * `POST /auth/login` body. The password is not held to the length policy here: a wrong-length
 * password is just a wrong password (401), so the policy cannot be probed through login.
 */
export const LoginBodySchema = z.object({
  email: EmailSchema,
  password: z.string().min(1).max(1024),
});
export type LoginBody = z.infer<typeof LoginBodySchema>;

/** An opaque refresh token: 32 random bytes, base64url (43 chars). Bounded to keep junk out. */
export const RefreshTokenSchema = z.string().min(1).max(256);

/** `POST /auth/refresh` and `POST /auth/logout` body. */
export const RefreshBodySchema = z.object({ refreshToken: RefreshTokenSchema });
export type RefreshBody = z.infer<typeof RefreshBodySchema>;

/**
 * `POST /auth/google` body: the Google **ID token** only. Email and name are never taken from the
 * client (Standards §10): the API reads them from the verified token. Unknown keys such as an
 * `email` are stripped. Google ID tokens are ~1 KB; the bound keeps junk out before any crypto.
 */
export const GoogleSignInBodySchema = z.object({ idToken: z.string().trim().min(1).max(4096) });
export type GoogleSignInBody = z.infer<typeof GoogleSignInBodySchema>;

/** `GET /me` — the signed-in player. `needsOnboarding` is true until they pick a username. */
export const MeSchema = z.object({
  id: z.uuid(),
  email: z.string().nullable(),
  username: z.string().nullable(),
  displayName: z.string(),
  avatarUrl: z.string().nullable(),
  needsOnboarding: z.boolean(),
});
export type Me = z.infer<typeof MeSchema>;

/** Answer of register, login and refresh: a fresh token pair plus the player. */
export const AuthResponseSchema = z.object({
  accessToken: z.string().min(1),
  refreshToken: z.string().min(1),
  user: MeSchema,
});
export type AuthResponse = z.infer<typeof AuthResponseSchema>;

/**
 * Socket.IO authentication. The client sends `io(url, { auth: { token: accessToken } })`.
 */
export const SocketAuthSchema = z.object({ token: z.string().min(1).max(4096) });

/**
 * Server → client: the access token of this connection expired. The server disconnects right
 * after; the client refreshes its tokens and reconnects with the new access token.
 */
export const AUTH_EXPIRED_EVENT = 'auth:expired';

/** `connect_error` messages of a rejected handshake. `AUTH_EXPIRED` means "refresh, then retry". */
export const SocketAuthError = {
  UNAUTHORIZED: 'UNAUTHORIZED',
  AUTH_EXPIRED: 'AUTH_EXPIRED',
} as const;
export type SocketAuthError = (typeof SocketAuthError)[keyof typeof SocketAuthError];
