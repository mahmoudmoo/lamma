import { RoomIdParamDto } from '../rooms/dto/rooms.dto';
import { VoiceController } from './voice.controller';

import type { VoiceService } from './voice.service';

describe('VoiceController', () => {
  it("asks the service for the caller's token", async () => {
    const token = jest.fn().mockResolvedValue({ token: 'jwt' });
    const controller = new VoiceController({ token } as unknown as VoiceService);

    await expect(
      controller.token({ userId: 'u1' }, Object.assign(new RoomIdParamDto(), { id: 'r1' })),
    ).resolves.toEqual({ token: 'jwt' });
    expect(token).toHaveBeenCalledWith('u1', 'r1');
  });
});
