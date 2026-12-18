import { Prisma } from '../generated/prisma/client';
import { EmailTakenError, UsernameTakenError, UsersRepository } from './users.repository';

import type { PrismaService } from '../database/prisma.service';

function setup() {
  const user = {
    findUnique: jest.fn().mockResolvedValue(null),
    create: jest.fn().mockResolvedValue({ id: 'u1' }),
  };
  return { user, repository: new UsersRepository({ user } as unknown as PrismaService) };
}

const NEW_USER = { email: 'a@b.co', passwordHash: '$argon2id$x', displayName: 'a' };

describe('UsersRepository (unit)', () => {
  it('looks users up by email and by id without selecting unrelated columns', async () => {
    const { user, repository } = setup();

    await repository.findByEmail('a@b.co');
    await repository.findById('u1');

    expect(user.findUnique).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({ where: { email: 'a@b.co' } }),
    );
    expect(user.findUnique).toHaveBeenNthCalledWith(
      2,
      expect.objectContaining({ where: { id: 'u1' } }),
    );
    expect((user.findUnique.mock.calls as [unknown][])[0]?.[0]).toMatchObject({
      select: { id: true, passwordHash: true, username: true },
    });
  });

  it('creates a password account', async () => {
    const { user, repository } = setup();

    await expect(repository.createWithPassword(NEW_USER)).resolves.toEqual({ id: 'u1' });
    expect(user.create).toHaveBeenCalledWith(expect.objectContaining({ data: NEW_USER }));
  });

  it('maps a unique violation to EmailTakenError', async () => {
    const { user, repository } = setup();
    user.create.mockRejectedValue(
      new Prisma.PrismaClientKnownRequestError('dup', { code: 'P2002', clientVersion: 'test' }),
    );

    await expect(repository.createWithPassword(NEW_USER)).rejects.toBeInstanceOf(EmailTakenError);
  });

  it('rethrows other errors', async () => {
    const { user, repository } = setup();
    user.create.mockRejectedValue(new Error('db down'));

    await expect(repository.createWithPassword(NEW_USER)).rejects.toThrow('db down');
  });
});

describe('UsersRepository profile (unit)', () => {
  function profileSetup() {
    const user = {
      findFirst: jest.fn().mockResolvedValue(null),
      update: jest.fn().mockResolvedValue({ id: 'u1' }),
    };
    return { user, repository: new UsersRepository({ user } as unknown as PrismaService) };
  }

  it('asks whether somebody else holds a username', async () => {
    const { user, repository } = profileSetup();

    await expect(repository.isUsernameTaken('nour', 'u1')).resolves.toBe(false);
    expect(user.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({ where: { username: 'nour', id: { not: 'u1' } } }),
    );

    user.findFirst.mockResolvedValue({ id: 'u2' });
    await expect(repository.isUsernameTaken('nour', 'u1')).resolves.toBe(true);
  });

  it('updates the profile of exactly the given user', async () => {
    const { user, repository } = profileSetup();
    const update = { username: 'nour', displayName: 'Nour' };

    await expect(repository.updateProfile('u1', update)).resolves.toEqual({ id: 'u1' });
    expect(user.update).toHaveBeenCalledWith(
      expect.objectContaining({ where: { id: 'u1' }, data: update }),
    );
  });

  it('maps a unique violation to UsernameTakenError and rethrows anything else', async () => {
    const { user, repository } = profileSetup();
    const update = { username: 'nour', displayName: 'Nour' };
    user.update.mockRejectedValueOnce(
      new Prisma.PrismaClientKnownRequestError('dup', { code: 'P2002', clientVersion: 'test' }),
    );

    await expect(repository.updateProfile('u1', update)).rejects.toBeInstanceOf(UsernameTakenError);

    user.update.mockRejectedValueOnce(new Error('boom'));
    await expect(repository.updateProfile('u1', update)).rejects.toThrow('boom');
  });

  describe('replaceAvatarUrl', () => {
    function withTransaction(rows: { avatarUrl: string | null }[]) {
      const tx = {
        $queryRaw: jest.fn().mockResolvedValue(rows),
        user: { update: jest.fn().mockResolvedValue({}) },
      };
      const prisma = {
        $transaction: jest.fn((run: (client: typeof tx) => Promise<unknown>) => run(tx)),
      };
      return { tx, repository: new UsersRepository(prisma as unknown as PrismaService) };
    }

    it('locks the row, swaps the URL and returns the one it replaced', async () => {
      const { tx, repository } = withTransaction([{ avatarUrl: 'https://old' }]);

      await expect(repository.replaceAvatarUrl('u1', 'https://new')).resolves.toEqual({
        previous: 'https://old',
      });
      expect(tx.user.update).toHaveBeenCalledWith({
        where: { id: 'u1' },
        data: { avatarUrl: 'https://new' },
      });
    });

    it('returns null and writes nothing when the account is gone', async () => {
      const { tx, repository } = withTransaction([]);

      await expect(repository.replaceAvatarUrl('u1', null)).resolves.toBeNull();
      expect(tx.user.update).not.toHaveBeenCalled();
    });
  });
});
