import { randomUUID } from 'node:crypto';

import { RefreshTokenRepository } from '../../src/auth/refresh-token.repository';
import { EmailTakenError, UsersRepository } from '../../src/users/users.repository';
import { useTestDatabase } from '../db';
import { createRefreshToken, createUser } from '../factories';

import type { PrismaService } from '../../src/database/prisma.service';

describe('UsersRepository (integration)', () => {
  const db = useTestDatabase();
  let repository: UsersRepository;

  beforeEach(() => {
    repository = new UsersRepository(db.prisma as unknown as PrismaService);
  });

  it('creates a password account without a username and finds it case-insensitively', async () => {
    const created = await repository.createWithPassword({
      email: 'nour.s@lamma.example',
      passwordHash: '$argon2id$x',
      displayName: 'nour.s',
    });

    expect(created).toMatchObject({ username: null, avatarUrl: null });
    await expect(repository.findByEmail('NOUR.S@lamma.example')).resolves.toEqual(created);
    await expect(repository.findById(created.id)).resolves.toEqual(created);
  });

  it('allows many accounts without a username (onboarding pending)', async () => {
    await createUser(db.prisma, { username: null });

    await expect(createUser(db.prisma, { username: null })).resolves.toMatchObject({
      username: null,
    });
  });

  it('maps a duplicate email (any case) to EmailTakenError', async () => {
    await createUser(db.prisma, { email: 'nour.s@lamma.example' });

    await expect(
      repository.createWithPassword({
        email: 'Nour.S@lamma.example',
        passwordHash: '$argon2id$x',
        displayName: 'x',
      }),
    ).rejects.toBeInstanceOf(EmailTakenError);
  });
});

describe('RefreshTokenRepository (integration)', () => {
  const db = useTestDatabase();
  let repository: RefreshTokenRepository;
  let userId: string;

  beforeEach(async () => {
    repository = new RefreshTokenRepository(db.prisma as unknown as PrismaService);
    ({ id: userId } = await createUser(db.prisma));
  });

  const nextToken = (familyId: string) => ({
    userId,
    familyId,
    tokenHash: randomUUID(),
    expiresAt: new Date(Date.now() + 60_000),
  });

  it('lets exactly one of two concurrent rotations of the same token win', async () => {
    const stored = await createRefreshToken(db.prisma, userId);

    const results = await Promise.all([
      repository.rotate(stored.id, nextToken(stored.familyId)),
      repository.rotate(stored.id, nextToken(stored.familyId)),
    ]);

    expect(results.filter((result) => result !== null)).toHaveLength(1);
    // The loser's token was rolled back: the family holds the old (revoked) token plus one new one.
    await expect(
      db.prisma.refreshToken.count({ where: { familyId: stored.familyId } }),
    ).resolves.toBe(2);
  });

  it('revokes every live token of a family and nothing else', async () => {
    const familyId = randomUUID();
    await createRefreshToken(db.prisma, userId, { familyId });
    await createRefreshToken(db.prisma, userId, { familyId });
    const other = await createRefreshToken(db.prisma, userId);

    await expect(repository.revokeFamily(familyId)).resolves.toBe(2);
    await expect(repository.revokeFamily(familyId)).resolves.toBe(0);
    await expect(repository.findByHash(other.tokenHash)).resolves.toMatchObject({
      revokedAt: null,
    });
  });
});
