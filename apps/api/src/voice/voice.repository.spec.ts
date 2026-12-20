import { VoiceRepository } from './voice.repository';

import type { PrismaService } from '../database/prisma.service';

describe('VoiceRepository', () => {
  it('counts only a seat in an open room as membership', async () => {
    const findFirst = jest.fn().mockResolvedValueOnce({ id: 's' }).mockResolvedValueOnce(null);
    const repository = new VoiceRepository({ roomSeat: { findFirst } } as unknown as PrismaService);

    await expect(repository.isMember('r1', 'u1')).resolves.toBe(true);
    await expect(repository.isMember('r1', 'u1')).resolves.toBe(false);
    expect(findFirst).toHaveBeenCalledWith({
      where: { roomId: 'r1', userId: 'u1', room: { status: { not: 'CLOSED' } } },
      select: { id: true },
    });
  });
});
