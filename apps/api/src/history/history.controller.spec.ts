import { HistoryController } from './history.controller';
import { MatchHistoryQueryDto, MatchIdParamDto } from './history.dto';

import type { HistoryService } from './history.service';

const ME = '11111111-1111-4111-8111-111111111111';
const M1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

describe('HistoryController', () => {
  it('lists and shows matches as the signed-in player', async () => {
    const service = {
      list: jest.fn().mockResolvedValue({ items: [], nextCursor: null }),
      get: jest.fn().mockResolvedValue({ id: M1 }),
    };
    const controller = new HistoryController(service as unknown as HistoryService);
    const principal = { userId: ME };

    await expect(
      controller.list(principal, Object.assign(new MatchHistoryQueryDto(), { limit: 20 })),
    ).resolves.toEqual({
      items: [],
      nextCursor: null,
    });
    await expect(
      controller.get(principal, Object.assign(new MatchIdParamDto(), { id: M1 }), ['ESTIMATION']),
    ).resolves.toEqual({
      id: M1,
    });
    expect(service.list).toHaveBeenCalledWith(ME, { limit: 20 });
    expect(service.get).toHaveBeenCalledWith(ME, M1, ['ESTIMATION']);
  });
});
