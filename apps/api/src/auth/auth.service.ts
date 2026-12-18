import { ConflictException, Injectable, Logger, UnauthorizedException } from '@nestjs/common';

import { type AuthResponse, ErrorCode, type LoginBody, type RegisterBody } from '@lamma/shared';

import { maskEmail } from '../common/logging/mask-email';
import { toMe } from '../users/to-me';
import { EmailTakenError, type UserRecord, UsersRepository } from '../users/users.repository';
import { PasswordHasher } from './password-hasher';
import { RefreshTokenRepository } from './refresh-token.repository';
import { TokenService } from './token.service';

/** Longest default display name taken from an email's local part. */
const DISPLAY_NAME_MAX = 30;

function invalidCredentials(): UnauthorizedException {
  return new UnauthorizedException({
    code: ErrorCode.INVALID_CREDENTIALS,
    message: 'Invalid email or password',
  });
}

function sessionExpired(): UnauthorizedException {
  return new UnauthorizedException({
    code: ErrorCode.SESSION_EXPIRED,
    message: 'Session expired, please sign in again',
  });
}

/** Until onboarding sets a real one: the email's local part ("nour.s@x.com" → "nour.s"). */
export function defaultDisplayName(email: string): string {
  const local = email.slice(0, Math.max(email.indexOf('@'), 0)).trim();
  return (local || 'Player').slice(0, DISPLAY_NAME_MAX);
}

/**
 * Email + password registration and sign-in, refresh-token rotation and sign-out.
 *
 * Security model (Standards §10): a short-lived JWT access token plus an opaque refresh token that
 * is rotated on every use. All tokens of one sign-in share a family. Presenting an already-rotated
 * (revoked) refresh token means two parties hold the same token — one of them stole it — so the
 * whole family is revoked (reuse detection) and both must sign in again.
 */
@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private readonly users: UsersRepository,
    private readonly refreshTokens: RefreshTokenRepository,
    private readonly passwords: PasswordHasher,
    private readonly tokens: TokenService,
  ) {}

  /**
   * Creates an account (no username yet: `needsOnboarding`) and starts a session.
   *
   * @throws ConflictException (409 `EMAIL_TAKEN`) when the email is already registered.
   */
  async register(input: RegisterBody): Promise<AuthResponse> {
    const passwordHash = await this.passwords.hash(input.password);
    let user: UserRecord;
    try {
      user = await this.users.createWithPassword({
        email: input.email,
        passwordHash,
        displayName: defaultDisplayName(input.email),
      });
    } catch (error) {
      if (error instanceof EmailTakenError) {
        throw new ConflictException({
          code: ErrorCode.EMAIL_TAKEN,
          message: 'An account with this email already exists',
        });
      }
      throw error;
    }
    return this.startSession(user);
  }

  /**
   * Checks credentials and starts a session.
   *
   * @throws UnauthorizedException `INVALID_CREDENTIALS` — identical for an unknown email, a
   * Google-only account and a wrong password, and every path runs one argon2 verification so
   * timing does not tell them apart either (account enumeration).
   */
  async login(input: LoginBody): Promise<AuthResponse> {
    const user = await this.users.findByEmail(input.email);
    const valid =
      user?.passwordHash != null
        ? await this.passwords.verify(user.passwordHash, input.password)
        : await this.passwords.verifyDummy(input.password);
    if (!user || !valid) {
      // Masked email only: logs must not hold PII (Standards §10).
      this.logger.warn({ emailMasked: maskEmail(input.email) }, 'Failed login attempt');
      throw invalidCredentials();
    }
    return this.startSession(user);
  }

  /**
   * Exchanges a refresh token for a new access + refresh token pair (rotation).
   *
   * @throws UnauthorizedException `SESSION_EXPIRED` when the token is unknown, expired or reused;
   * on reuse the token's whole family is revoked first.
   */
  async refresh(rawToken: string): Promise<AuthResponse> {
    const hash = this.tokens.hashRefreshToken(rawToken);
    const stored = await this.refreshTokens.findByHash(hash);
    if (!stored || !this.tokens.hashesEqual(stored.tokenHash, hash)) {
      throw sessionExpired();
    }
    if (stored.revokedAt !== null) {
      await this.revokeFamily(stored.familyId, stored.userId);
      throw sessionExpired();
    }
    if (stored.expiresAt.getTime() <= Date.now()) {
      throw sessionExpired();
    }

    const user = await this.users.findById(stored.userId);
    if (!user) {
      throw sessionExpired();
    }
    const next = this.tokens.generateRefreshToken();
    const rotated = await this.refreshTokens.rotate(
      stored.id,
      this.newTokenRow(user.id, stored.familyId, next.hash),
    );
    if (!rotated) {
      // Another request rotated this token first: the same token was used twice.
      await this.revokeFamily(stored.familyId, stored.userId);
      throw sessionExpired();
    }
    return this.buildResponse(user, next.token);
  }

  /**
   * Signs this device out: revokes the presented token's whole family, so no token of this
   * sign-in (e.g. one a racing refresh just issued) stays usable. Other devices keep their own
   * families. Idempotent, and silent for unknown tokens: the answer must not reveal whether a
   * token exists.
   */
  async logout(rawToken: string): Promise<void> {
    const hash = this.tokens.hashRefreshToken(rawToken);
    const stored = await this.refreshTokens.findByHash(hash);
    if (stored && this.tokens.hashesEqual(stored.tokenHash, hash)) {
      await this.refreshTokens.revokeFamily(stored.familyId);
    }
  }

  /**
   * Starts a new session (a fresh refresh-token family) for a user another flow has already
   * authenticated, e.g. Google sign-in (LAM-48). Callers must have proven who the user is.
   */
  async startSession(user: UserRecord): Promise<AuthResponse> {
    const refresh = this.tokens.generateRefreshToken();
    await this.refreshTokens.create(
      this.newTokenRow(user.id, this.tokens.newFamilyId(), refresh.hash),
    );
    return this.buildResponse(user, refresh.token);
  }

  private buildResponse(user: UserRecord, refreshToken: string): AuthResponse {
    return {
      accessToken: this.tokens.signAccessToken(user.id),
      refreshToken,
      user: toMe(user),
    };
  }

  private newTokenRow(userId: string, familyId: string, tokenHash: string) {
    return {
      userId,
      familyId,
      tokenHash,
      expiresAt: new Date(Date.now() + this.tokens.refreshTokenTtlMs),
    };
  }

  private async revokeFamily(familyId: string, userId: string): Promise<void> {
    const revoked = await this.refreshTokens.revokeFamily(familyId);
    // Ids and counts only: no email or token in logs (Standards §10).
    this.logger.warn({ userId, revoked }, 'Refresh token reuse detected; token family revoked');
  }
}
