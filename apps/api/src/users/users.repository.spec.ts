import { Prisma } from '../generated/prisma/client';
import { EmailTakenError, UsersRepository } from './users.repository';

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
