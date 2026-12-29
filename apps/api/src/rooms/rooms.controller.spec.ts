import { CreateRoomDto, JoinRoomDto, RoomIdParamDto } from './dto/rooms.dto';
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
  const games = ['ESTIMATION', 'TARNEEB'] as const;

  it('passes the signed-in player, and what their app can show, to every route', async () => {
    const { service, controller } = setup();

    const room = Object.assign(new CreateRoomDto(), { gameType: 'ESTIMATION' as const });
    await expect(controller.create(principal, room, games)).resolves.toEqual({
      id: 'r1',
      code: 'ABCDEF',
    });
    await controller.join(principal, Object.assign(new JoinRoomDto(), { code: 'ABCDEF' }), games);
    await controller.get(principal, Object.assign(new RoomIdParamDto(), { id: 'r1' }), games);
    await controller.invites(principal);

    expect(service.create).toHaveBeenCalledWith('u1', 'ESTIMATION', games);
    expect(service.joinByCode).toHaveBeenCalledWith('u1', 'ABCDEF', games);
    expect(service.get).toHaveBeenCalledWith('u1', 'r1', games);
    expect(service.listInvites).toHaveBeenCalledWith('u1');
  });
});
