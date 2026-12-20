import { Prisma } from '../generated/prisma/client';
import { AuthIdentityRepository, IdentityConflictError } from './auth-identity.repository';

import type { PrismaService } from '../database/prisma.service';

const unique = () =>
  new Prisma.PrismaClientKnownRequestError('dup', { code: 'P2002', clientVersion: 'test' });

function setup() {
  const authIdentity = {
    findUnique: jest.fn().mockResolvedValue(null),
    count: jest.fn().mockResolvedValue(0),
    create: jest.fn().mockResolvedValue({}),
  };
  const user = {
    create: jest.fn().mockResolvedValue({ id: 'u1' }),
    update: jest.fn().mockResolvedValue({ id: 'u1' }),
  };
  const refreshToken = { updateMany: jest.fn().mockResolvedValue({ count: 0 }) };
  const $transaction = jest.fn((ops: Promise<unknown>[]) => Promise.all(ops));
  const repository = new AuthIdentityRepository({
    authIdentity,
    user,
    refreshToken,
    $transaction,
  } as unknown as PrismaService);
  return { authIdentity, user, refreshToken, $transaction, repository };
}

describe('AuthIdentityRepository (unit)', () => {
  it('looks a Google account up by (google, sub) and returns its user', async () => {
    const { authIdentity, repository } = setup();
    authIdentity.findUnique.mockResolvedValue({ user: { id: 'u1' } });

    await expect(repository.findUserByGoogleSubject('sub-1')).resolves.toEqual({ id: 'u1' });
    expect(authIdentity.findUnique).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { provider_subject: { provider: 'google', subject: 'sub-1' } },
      }),
    );
  });

  it('returns null for an unknown sub', async () => {
    await expect(setup().repository.findUserByGoogleSubject('nope')).resolves.toBeNull();
  });

  it('reports whether a user has a Google identity', async () => {
    const { authIdentity, repository } = setup();
    authIdentity.count.mockResolvedValueOnce(1).mockResolvedValueOnce(0);

    await expect(repository.hasGoogleIdentity('u1')).resolves.toBe(true);
    await expect(repository.hasGoogleIdentity('u2')).resolves.toBe(false);
    expect(authIdentity.count).toHaveBeenCalledWith({
      where: { userId: 'u1', provider: 'google' },
    });
  });

  it('links a Google account, drops the unproven password and ends older sessions, together', async () => {
    const { authIdentity, user, refreshToken, $transaction, repository } = setup();

    await repository.linkGoogle('u1', 'sub-1');

    expect($transaction).toHaveBeenCalledTimes(1);
    expect(authIdentity.create).toHaveBeenCalledWith({
      data: { userId: 'u1', provider: 'google', subject: 'sub-1' },
    });
    expect(user.update).toHaveBeenCalledWith({
      where: { id: 'u1' },
      data: { passwordHash: null },
    });
    expect(refreshToken.updateMany).toHaveBeenCalledWith({
      where: { userId: 'u1', revokedAt: null },
      data: { revokedAt: expect.any(Date) as Date },
    });
  });

  it('creates a password-less player without a username, together with its identity', async () => {
    const { user, repository } = setup();

    await repository.createGoogleUser({
      email: 'nour@lamma.example',
      displayName: 'Nour',
      subject: 'sub-1',
    });

    expect(user.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: {
          email: 'nour@lamma.example',
          displayName: 'Nour',
          passwordHash: null,
          identities: { create: { provider: 'google', subject: 'sub-1' } },
        },
      }),
    );
  });

  it('maps unique violations to IdentityConflictError and rethrows anything else', async () => {
    const { authIdentity, user, repository } = setup();
    const boom = new Error('boom');
    authIdentity.create.mockRejectedValueOnce(unique()).mockRejectedValueOnce(boom);
    user.create.mockRejectedValueOnce(unique()).mockRejectedValueOnce(boom);
    const newUser = { email: 'n@l.eg', displayName: 'N', subject: 's' };

    await expect(repository.linkGoogle('u1', 's')).rejects.toBeInstanceOf(IdentityConflictError);
    await expect(repository.linkGoogle('u1', 's')).rejects.toBe(boom);
    await expect(repository.createGoogleUser(newUser)).rejects.toBeInstanceOf(
      IdentityConflictError,
    );
    await expect(repository.createGoogleUser(newUser)).rejects.toBe(boom);
  });
});
