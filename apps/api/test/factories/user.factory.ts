import { createHash, randomUUID } from 'node:crypto';

import { nextSequence } from './sequence';

import type {
  AuthIdentity,
  Prisma,
  PrismaClient,
  RefreshToken,
  User,
} from '../../src/generated/prisma/client';

/** Not a real argon2 hash: tests that need a login hash a password themselves. */
export const FAKE_PASSWORD_HASH = '$argon2id$v=19$m=65536,t=3,p=4$not-a-real-hash';

export function buildUser(
  overrides: Partial<Prisma.UserUncheckedCreateInput> = {},
): Prisma.UserUncheckedCreateInput {
  const n = nextSequence();
  return {
    email: `user-${n}@test.example`,
    passwordHash: FAKE_PASSWORD_HASH,
    username: `player_${n}`,
    displayName: `Player ${n}`,
    ...overrides,
  };
}

export function createUser(
  prisma: PrismaClient,
  overrides: Partial<Prisma.UserUncheckedCreateInput> = {},
): Promise<User> {
  return prisma.user.create({ data: buildUser(overrides) });
}

/** A Google identity linked to `userId`. */
export function createAuthIdentity(
  prisma: PrismaClient,
  userId: string,
  overrides: Partial<Prisma.AuthIdentityUncheckedCreateInput> = {},
): Promise<AuthIdentity> {
  return prisma.authIdentity.create({
    data: { provider: 'google', subject: `google-sub-${nextSequence()}`, userId, ...overrides },
  });
}

/** A live refresh token (30 days, its own family); the hash is of a random, discarded token. */
export function createRefreshToken(
  prisma: PrismaClient,
  userId: string,
  overrides: Partial<Prisma.RefreshTokenUncheckedCreateInput> = {},
): Promise<RefreshToken> {
  return prisma.refreshToken.create({
    data: {
      tokenHash: createHash('sha256').update(randomUUID()).digest('hex'),
      familyId: randomUUID(),
      userId,
      expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000),
      ...overrides,
    },
  });
}
