import { Injectable } from '@nestjs/common';

import { isUniqueViolation } from '../database/prisma-errors';
import { PrismaService } from '../database/prisma.service';
import { USER_RECORD_SELECT, type UserRecord } from '../users/users.repository';

/** `AuthIdentity.provider` of a Google account. */
export const GOOGLE_PROVIDER = 'google';

export interface NewGoogleUser {
  /** Verified by Google and already lower-cased. */
  email: string;
  displayName: string;
  /** Google `sub`. */
  subject: string;
}

/**
 * A unique constraint fired: another request created the same identity or email first (two
 * taps on "Continue with Google"). The caller re-reads instead of failing.
 */
export class IdentityConflictError extends Error {
  constructor() {
    super('Identity or email already exists');
    this.name = 'IdentityConflictError';
  }
}

/**
 * External sign-in identities (`AuthIdentity`). Only Google exists today, so the methods name it;
 * the `(provider, subject)` unique key is what makes one Google account map to one Lamma player.
 */
@Injectable()
export class AuthIdentityRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** The user a Google account (`sub`) is linked to, if any. */
  async findUserByGoogleSubject(subject: string): Promise<UserRecord | null> {
    const identity = await this.prisma.authIdentity.findUnique({
      where: { provider_subject: { provider: GOOGLE_PROVIDER, subject } },
      select: { user: { select: USER_RECORD_SELECT } },
    });
    return identity?.user ?? null;
  }

  /** Whether the user already has a Google account linked (any `sub`). */
  async hasGoogleIdentity(userId: string): Promise<boolean> {
    const count = await this.prisma.authIdentity.count({
      where: { userId, provider: GOOGLE_PROVIDER },
    });
    return count > 0;
  }

  /**
   * Links a Google account to an existing user, in one transaction with two more writes:
   *
   * - the password is removed, and
   * - every refresh token the account had is revoked.
   *
   * Lamma never verified that whoever chose the password owns the email; Google just did. Without
   * this, someone who registered the address first could keep a way into the account after its
   * real owner signs in with Google (account pre-hijacking, LAM-67). The owner keeps Google.
   *
   * @throws IdentityConflictError when this `sub` was linked concurrently.
   */
  async linkGoogle(userId: string, subject: string): Promise<void> {
    try {
      await this.prisma.$transaction([
        this.prisma.authIdentity.create({
          data: { userId, provider: GOOGLE_PROVIDER, subject },
        }),
        this.prisma.user.update({ where: { id: userId }, data: { passwordHash: null } }),
        this.prisma.refreshToken.updateMany({
          where: { userId, revokedAt: null },
          data: { revokedAt: new Date() },
        }),
      ]);
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new IdentityConflictError();
      }
      throw error;
    }
  }

  /**
   * Creates a password-less player without a username (picked during onboarding, so the answer
   * says `needsOnboarding`) and its Google identity in one statement: there is never a user
   * without a way to sign in.
   *
   * @throws IdentityConflictError when the email or `sub` was registered concurrently.
   */
  async createGoogleUser(user: NewGoogleUser): Promise<UserRecord> {
    try {
      return await this.prisma.user.create({
        data: {
          email: user.email,
          displayName: user.displayName,
          passwordHash: null,
          identities: { create: { provider: GOOGLE_PROVIDER, subject: user.subject } },
        },
        select: USER_RECORD_SELECT,
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new IdentityConflictError();
      }
      throw error;
    }
  }
}
