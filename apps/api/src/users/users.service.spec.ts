import { ConflictException, HttpException, UnauthorizedException } from '@nestjs/common';

import { UsernameTakenError, type UserRecord, type UsersRepository } from './users.repository';
import { UsersService } from './users.service';

const DAY_MS = 86_400_000;

const user: UserRecord = {
  id: 'u1',
  email: 'nour.s@lamma.example',
  passwordHash: '$argon2id$secret',
  username: 'nour.s',
  displayName: 'نور',
  avatarUrl: 'https://cdn.example/a.webp',
  usernameChangedAt: null,
};

function setup(record: UserRecord | null = user) {
  const users = {
    findById: jest.fn().mockResolvedValue(record),
    isUsernameTaken: jest.fn().mockResolvedValue(false),
    updateProfile: jest.fn().mockImplementation((_id: string, update: object) => ({
      ...(record ?? user),
      ...update,
    })),
  };
  return { users, service: new UsersService(users as unknown as UsersRepository) };
}

const principal = { userId: 'u1' };

describe('UsersService.me', () => {
  it('returns the player behind the token', async () => {
    const { users, service } = setup();

    await expect(service.me(principal)).resolves.toEqual({
      id: 'u1',
      email: 'nour.s@lamma.example',
      username: 'nour.s',
      displayName: 'نور',
      avatarUrl: 'https://cdn.example/a.webp',
      needsOnboarding: false,
    });
    expect(users.findById).toHaveBeenCalledWith('u1');
  });

  it('answers 401 when the account behind a live token is gone', async () => {
    const { service } = setup(null);

    await expect(service.me({ userId: 'gone' })).rejects.toThrow(UnauthorizedException);
  });
});

describe('UsersService.usernameAvailability', () => {
  it('is available for a free, well-formed name (normalized first)', async () => {
    const { users, service } = setup();

    await expect(service.usernameAvailability(principal, ' Free_Name ')).resolves.toEqual({
      available: true,
    });
    expect(users.isUsernameTaken).toHaveBeenCalledWith('free_name', 'u1');
  });

  it.each(['ab', 'bad name', '.dot', ''])('answers INVALID for %j without a lookup', async (u) => {
    const { users, service } = setup();

    await expect(service.usernameAvailability(principal, u)).resolves.toEqual({
      available: false,
      reason: 'INVALID',
    });
    expect(users.isUsernameTaken).not.toHaveBeenCalled();
  });

  it('answers RESERVED for protected names', async () => {
    const { service } = setup();

    await expect(service.usernameAvailability(principal, 'Admin')).resolves.toEqual({
      available: false,
      reason: 'RESERVED',
    });
  });

  it('answers TAKEN when another account has it', async () => {
    const { users, service } = setup();
    users.isUsernameTaken.mockResolvedValue(true);

    await expect(service.usernameAvailability(principal, 'taken_one')).resolves.toEqual({
      available: false,
      reason: 'TAKEN',
    });
  });
});

describe('UsersService.updateProfile', () => {
  const body = { username: 'new_name', displayName: 'نور' };

  it('sets the first username without starting the cooldown', async () => {
    const { users, service } = setup({ ...user, username: null });

    const me = await service.updateProfile(principal, body);

    expect(users.updateProfile).toHaveBeenCalledWith('u1', {
      username: 'new_name',
      displayName: 'نور',
    });
    expect(me).toMatchObject({ username: 'new_name', needsOnboarding: false });
  });

  it('starts the cooldown when an existing username changes', async () => {
    const { users, service } = setup();

    await service.updateProfile(principal, body);

    expect(users.updateProfile).toHaveBeenCalledWith(
      'u1',
      expect.objectContaining({ usernameChangedAt: expect.any(Date) as Date }),
    );
  });

  it('allows a change once the 30 days are over', async () => {
    const { service } = setup({ ...user, usernameChangedAt: new Date(Date.now() - 31 * DAY_MS) });

    await expect(service.updateProfile(principal, body)).resolves.toMatchObject({
      username: 'new_name',
    });
  });

  it('refuses a second change within 30 days with 429 USERNAME_COOLDOWN', async () => {
    const { users, service } = setup({ ...user, usernameChangedAt: new Date(Date.now() - DAY_MS) });

    const error = await service.updateProfile(principal, body).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(HttpException);
    expect((error as HttpException).getStatus()).toBe(429);
    expect((error as HttpException).getResponse()).toMatchObject({ code: 'USERNAME_COOLDOWN' });
    expect(users.updateProfile).not.toHaveBeenCalled();
  });

  it('still lets the display name change during the cooldown', async () => {
    const { users, service } = setup({ ...user, usernameChangedAt: new Date() });

    await service.updateProfile(principal, { username: 'nour.s', displayName: 'Nour' });

    expect(users.updateProfile).toHaveBeenCalledWith('u1', {
      username: 'nour.s',
      displayName: 'Nour',
    });
  });

  it('maps a unique violation to 409 USERNAME_TAKEN', async () => {
    const { users, service } = setup({ ...user, username: null });
    users.updateProfile.mockRejectedValue(new UsernameTakenError());

    const error = await service.updateProfile(principal, body).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(ConflictException);
    expect((error as ConflictException).getResponse()).toMatchObject({ code: 'USERNAME_TAKEN' });
  });

  it('rethrows unexpected repository errors', async () => {
    const { users, service } = setup();
    users.updateProfile.mockRejectedValue(new Error('db down'));

    await expect(service.updateProfile(principal, body)).rejects.toThrow('db down');
  });

  it('answers 401 for a deleted account', async () => {
    const { service } = setup(null);

    await expect(service.updateProfile(principal, body)).rejects.toThrow(UnauthorizedException);
  });
});
