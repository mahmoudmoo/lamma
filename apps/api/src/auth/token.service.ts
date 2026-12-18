import { createHash, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';

import { Injectable } from '@nestjs/common';
import { JwtService, TokenExpiredError } from '@nestjs/jwt';
import { z } from 'zod';

import { AppConfigService } from '../config/app-config.service';

import type { AuthPrincipal } from './principal';

/** Pinned on signing and verification: a token minted for another app/audience is rejected. */
const ISSUER = 'lamma-api';
const AUDIENCE = 'lamma-app';

export interface IssuedRefreshToken {
  /** Raw value: goes to the client only, never to the database or logs. */
  token: string;
  /** SHA-256 hex digest stored in `RefreshToken.tokenHash`. */
  hash: string;
}

/** A verified access token: who it is for and when it stops being valid. */
export interface VerifiedAccessToken extends AuthPrincipal {
  /** Expiry as epoch milliseconds (the JWT `exp` claim). */
  expiresAt: number;
}

/** Outcome of checking an access token. `expired` is told apart so sockets can say "refresh". */
export type AccessTokenCheck =
  { status: 'valid'; token: VerifiedAccessToken } | { status: 'expired' } | { status: 'invalid' };

const ClaimsSchema = z.object({
  sub: z.uuid(),
  exp: z.number().int().positive(),
});

/**
 * Issues and checks session tokens.
 *
 * Access token: JWT HS256 with `{ sub, exp, iss, aud }`. The algorithm is pinned on verification so
 * a token signed with `none` or an asymmetric key can never be accepted (algorithm confusion).
 * Refresh token: 32 random bytes, opaque — only its SHA-256 is persisted. A fast hash is fine here
 * (unlike passwords) because the input has 256 bits of entropy and cannot be brute-forced.
 */
@Injectable()
export class TokenService {
  private readonly jwt = new JwtService();

  constructor(private readonly config: AppConfigService) {}

  /** Access-token lifetime in seconds (`JWT_ACCESS_TTL_SECONDS`, 15 min by default). */
  get accessTokenTtlSeconds(): number {
    return this.config.get('JWT_ACCESS_TTL_SECONDS');
  }

  /** Refresh-token lifetime in milliseconds (`REFRESH_TOKEN_TTL_DAYS`, 30 days by default). */
  get refreshTokenTtlMs(): number {
    return this.config.get('REFRESH_TOKEN_TTL_DAYS') * 24 * 60 * 60 * 1000;
  }

  /** Signs a short-lived access token for the user. */
  signAccessToken(userId: string): string {
    return this.jwt.sign(
      { sub: userId },
      {
        secret: this.config.get('JWT_SECRET'),
        algorithm: 'HS256',
        expiresIn: this.accessTokenTtlSeconds,
        issuer: ISSUER,
        audience: AUDIENCE,
      },
    );
  }

  /**
   * Checks an access token. Anything other than a well-formed, correctly signed, unexpired token
   * of ours is `invalid` (absent, malformed, forged, wrong issuer/audience, bad claims).
   */
  checkAccessToken(token: string | undefined): AccessTokenCheck {
    if (!token) {
      return { status: 'invalid' };
    }
    try {
      const claims = ClaimsSchema.safeParse(
        this.jwt.verify<object>(token, {
          secret: this.config.get('JWT_SECRET'),
          algorithms: ['HS256'],
          issuer: ISSUER,
          audience: AUDIENCE,
        }),
      );
      return claims.success
        ? {
            status: 'valid',
            token: { userId: claims.data.sub, expiresAt: claims.data.exp * 1000 },
          }
        : { status: 'invalid' };
    } catch (error) {
      // Only a token that is otherwise valid reaches the expiry check, so "expired" never
      // confirms anything about a forged token.
      return error instanceof TokenExpiredError ? { status: 'expired' } : { status: 'invalid' };
    }
  }

  /** The principal of a valid access token, or `null` for anything else. */
  verifyAccessToken(token: string | undefined): AuthPrincipal | null {
    const check = this.checkAccessToken(token);
    return check.status === 'valid' ? { userId: check.token.userId } : null;
  }

  /** A fresh opaque refresh token and the hash to store for it. */
  generateRefreshToken(): IssuedRefreshToken {
    const token = randomBytes(32).toString('base64url');
    return { token, hash: this.hashRefreshToken(token) };
  }

  /** Id shared by every token of one sign-in, so reuse can revoke exactly that chain. */
  newFamilyId(): string {
    return randomUUID();
  }

  hashRefreshToken(token: string): string {
    return createHash('sha256').update(token).digest('hex');
  }

  /**
   * Constant-time comparison of two hex digests. The database lookup already matched by hash;
   * this re-check guards against a lookup that is not exact (collation, future refactors)
   * without leaking how many leading characters matched.
   */
  hashesEqual(a: string, b: string): boolean {
    const left = Buffer.from(a, 'hex');
    const right = Buffer.from(b, 'hex');
    return left.length === right.length && left.length > 0 && timingSafeEqual(left, right);
  }
}
