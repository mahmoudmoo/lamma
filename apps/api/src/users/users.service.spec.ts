import { UnauthorizedException } from '@nestjs/common';

import { toMe } from './to-me';
import { UsersService } from './users.service';

import type { UserRecord, UsersRepository } from './users.repository';

const user: UserRecord = {
  id: 'u1',
  email: 'nour.s@lamma.example',
  passwordHash: '$argon2id$secret',
  username: 'nour.s',
  displayName: 'نور',
  avatarUrl: 'https://cdn.example/a.webp',
};

describe('UsersService', () => {
  it('returns the player behind the token', async () => {
    const users = { findById: jest.fn().mockResolvedValue(user) };
    const service = new UsersService(users as unknown as UsersRepository);

    await expect(service.me({ userId: 'u1' })).resolves.toEqual({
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
    const users = { findById: jest.fn().mockResolvedValue(null) };
    const service = new UsersService(users as unknown as UsersRepository);

    await expect(service.me({ userId: 'gone' })).rejects.toThrow(UnauthorizedException);
  });
});

describe('toMe', () => {
  it('never exposes the password hash', () => {
    expect(JSON.stringify(toMe(user))).not.toContain('argon2');
  });

  it('flags a player without a username for onboarding', () => {
    expect(toMe({ ...user, username: null }).needsOnboarding).toBe(true);
  });
});
