import { UsersController } from './users.controller';

import type { UsersService } from './users.service';

describe('UsersController', () => {
  it('answers GET /me for the principal from the token', async () => {
    const me = { id: 'u1' };
    const users = { me: jest.fn().mockResolvedValue(me) };
    const controller = new UsersController(users as unknown as UsersService);

    await expect(controller.me({ userId: 'u1' })).resolves.toBe(me);
    expect(users.me).toHaveBeenCalledWith({ userId: 'u1' });
  });
});
