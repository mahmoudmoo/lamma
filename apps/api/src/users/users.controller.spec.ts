import { UpdateProfileDto, UsernameAvailabilityQueryDto } from './dto/users.dto';
import { UsersController } from './users.controller';

import type { AvatarService } from './avatar/avatar.service';
import type { UsersService } from './users.service';

function setup() {
  const users = {
    me: jest.fn().mockResolvedValue({ id: 'u1' }),
    usernameAvailability: jest.fn().mockResolvedValue({ available: true }),
    updateProfile: jest.fn().mockResolvedValue({ id: 'u1', username: 'nour' }),
  };
  const avatars = {
    upload: jest.fn().mockResolvedValue({ avatarUrl: 'https://cdn.example/a.webp' }),
    remove: jest.fn().mockResolvedValue(undefined),
  };
  const controller = new UsersController(
    users as unknown as UsersService,
    avatars as unknown as AvatarService,
  );
  return { users, avatars, controller };
}

describe('UsersController', () => {
  it('answers GET /me for the principal from the token', async () => {
    const { users, controller } = setup();

    await expect(controller.me({ userId: 'u1' })).resolves.toEqual({ id: 'u1' });
    expect(users.me).toHaveBeenCalledWith({ userId: 'u1' });
  });

  it('answers GET /users/username-available for the principal', async () => {
    const { users, controller } = setup();

    await expect(
      controller.usernameAvailable(
        { userId: 'u1' },
        Object.assign(new UsernameAvailabilityQueryDto(), { u: 'nour' }),
      ),
    ).resolves.toEqual({
      available: true,
    });
    expect(users.usernameAvailability).toHaveBeenCalledWith({ userId: 'u1' }, 'nour');
  });

  it('answers PUT /me/profile for the principal, never for a user id in the body', async () => {
    const { users, controller } = setup();
    const body = Object.assign(new UpdateProfileDto(), { username: 'nour', displayName: 'Nour' });

    await expect(controller.updateProfile({ userId: 'u1' }, body)).resolves.toMatchObject({
      username: 'nour',
    });
    expect(users.updateProfile).toHaveBeenCalledWith({ userId: 'u1' }, body);
  });

  it('hands the uploaded bytes to the avatar service for the principal', async () => {
    const { avatars, controller } = setup();
    const buffer = Buffer.from('img');

    await expect(controller.uploadAvatar({ userId: 'u1' }, { buffer })).resolves.toEqual({
      avatarUrl: 'https://cdn.example/a.webp',
    });
    expect(avatars.upload).toHaveBeenCalledWith({ userId: 'u1' }, buffer);

    await controller.uploadAvatar({ userId: 'u1' }, undefined);
    expect(avatars.upload).toHaveBeenLastCalledWith({ userId: 'u1' }, undefined);
  });

  it('removes the avatar of the principal', async () => {
    const { avatars, controller } = setup();

    await expect(controller.removeAvatar({ userId: 'u1' })).resolves.toBeUndefined();
    expect(avatars.remove).toHaveBeenCalledWith({ userId: 'u1' });
  });
});
