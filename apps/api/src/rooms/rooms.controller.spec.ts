import { JoinRoomDto, RoomIdParamDto } from './dto/rooms.dto';
import { RoomsController } from './rooms.controller';

import type { RoomsService } from './rooms.service';

describe('RoomsController', () => {
  function setup() {
    const service = {
      create: jest.fn().mockResolvedValue({ id: 'r1', code: 'ABCDEF' }),
      joinByCode: jest.fn().mockResolvedValue({ id: 'r1' }),
      get: jest.fn().mockResolvedValue({ id: 'r1' }),
      listInvites: jest.fn().mockResolvedValue([]),
    };
    return { service, controller: new RoomsController(service as unknown as RoomsService) };
  }
  const principal = { userId: 'u1' };

  it('passes the signed-in player to every route', async () => {
    const { service, controller } = setup();

    await expect(controller.create(principal)).resolves.toEqual({ id: 'r1', code: 'ABCDEF' });
    await controller.join(principal, Object.assign(new JoinRoomDto(), { code: 'ABCDEF' }));
    await controller.get(principal, Object.assign(new RoomIdParamDto(), { id: 'r1' }));
    await controller.invites(principal);

    expect(service.create).toHaveBeenCalledWith('u1');
    expect(service.joinByCode).toHaveBeenCalledWith('u1', 'ABCDEF');
    expect(service.get).toHaveBeenCalledWith('u1', 'r1');
    expect(service.listInvites).toHaveBeenCalledWith('u1');
  });
});
