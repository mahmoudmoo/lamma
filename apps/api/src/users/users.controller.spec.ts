import { UpdateProfileDto, UsernameAvailabilityQueryDto } from './dto/users.dto';
import { UsersController } from './users.controller';

import type { UsersService } from './users.service';

function setup() {
  const users = {
    me: jest.fn().mockResolvedValue({ id: 'u1' }),
    usernameAvailability: jest.fn().mockResolvedValue({ available: true }),
    updateProfile: jest.fn().mockResolvedValue({ id: 'u1', username: 'nour' }),
  };
  return { users, controller: new UsersController(users as unknown as UsersService) };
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
});
