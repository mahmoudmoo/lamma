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

const USER_RECORD_SELECT = {
  id: true,
  email: true,
  passwordHash: true,
  username: true,
  displayName: true,
  avatarUrl: true,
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
}
