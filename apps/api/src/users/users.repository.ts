import { Injectable } from '@nestjs/common';

import { isUniqueViolation } from '../database/prisma-errors';
import { PrismaService } from '../database/prisma.service';

import type { Prisma } from '../generated/prisma/client';

/** The fields auth and `/me` need about a user. `passwordHash` never leaves the auth service. */
export interface UserRecord {
  id: string;
  email: string | null;
  passwordHash: string | null;
  username: string | null;
  displayName: string;
  avatarUrl: string | null;
  /** When an existing username was last changed; null if never (the first pick is free). */
  usernameChangedAt: Date | null;
}

export interface NewPasswordUser {
  /** Already normalized (trimmed, lower-cased). */
  email: string;
  passwordHash: string;
  displayName: string;
}

/** Thrown by `createWithPassword` when the email is already registered. */
export class EmailTakenError extends Error {
  constructor() {
    super('Email already registered');
    this.name = 'EmailTakenError';
  }
}

/** Thrown by `updateProfile` when another account already has the username. */
export class UsernameTakenError extends Error {
  constructor() {
    super('Username already taken');
    this.name = 'UsernameTakenError';
  }
}

export interface ProfileUpdate {
  /** Already normalized (trimmed, lower-cased) and validated. */
  username: string;
  displayName: string;
  /** Set only when an existing username changes: starts the 30-day cooldown. */
  usernameChangedAt?: Date;
}

export const USER_RECORD_SELECT = {
  id: true,
  email: true,
  passwordHash: true,
  username: true,
  displayName: true,
  avatarUrl: true,
  usernameChangedAt: true,
} satisfies Prisma.UserSelect;

/** Database access for users (module pattern: the only layer that touches Prisma). */
@Injectable()
export class UsersRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** Case-insensitive thanks to the `citext` column. */
  findByEmail(email: string): Promise<UserRecord | null> {
    return this.prisma.user.findUnique({ where: { email }, select: USER_RECORD_SELECT });
  }

  findById(id: string): Promise<UserRecord | null> {
    return this.prisma.user.findUnique({ where: { id }, select: USER_RECORD_SELECT });
  }

  /**
   * Creates an email + password account without a username (picked during onboarding).
   * Relies on the unique index instead of a "check then insert", which two concurrent sign-ups
   * with the same email would race past.
   *
   * @throws EmailTakenError when the email is already registered.
   */
  async createWithPassword(user: NewPasswordUser): Promise<UserRecord> {
    try {
      return await this.prisma.user.create({ data: user, select: USER_RECORD_SELECT });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new EmailTakenError();
      }
      throw error;
    }
  }

  /**
   * Whether another account holds `username` (compared case-insensitively: `citext` column).
   * Advisory only (it feeds the live check): `updateProfile` relies on the unique index.
   */
  async isUsernameTaken(username: string, exceptUserId: string): Promise<boolean> {
    const holder = await this.prisma.user.findFirst({
      where: { username, id: { not: exceptUserId } },
      select: { id: true },
    });
    return holder !== null;
  }

  /**
   * Sets the username and display name in one write.
   *
   * @throws UsernameTakenError when the unique index rejects the username (a concurrent claim
   * wins over any "check then write").
   */
  async updateProfile(userId: string, update: ProfileUpdate): Promise<UserRecord> {
    try {
      return await this.prisma.user.update({
        where: { id: userId },
        data: update,
        select: USER_RECORD_SELECT,
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new UsernameTakenError();
      }
      throw error;
    }
  }

  /**
   * Swaps the avatar URL and returns the one it replaced, in one transaction so two uploads at once
   * each get back the URL they really replaced (and none is orphaned in storage).
   *
   * @returns null when the account no longer exists.
   */
  replaceAvatarUrl(
    userId: string,
    avatarUrl: string | null,
  ): Promise<{ previous: string | null } | null> {
    return this.prisma.$transaction(async (tx) => {
      const rows = await tx.$queryRaw<{ avatarUrl: string | null }[]>`
        SELECT "avatarUrl" FROM "User" WHERE "id" = ${userId}::uuid FOR UPDATE`;
      const row = rows[0];
      if (row === undefined) {
        return null;
      }
      await tx.user.update({ where: { id: userId }, data: { avatarUrl } });
      return { previous: row.avatarUrl };
    });
  }
}
