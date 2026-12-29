import { DEFAULT_ROOM_RULES } from '@lamma/shared';

import { RulesController } from './rules.controller';
import { GameTypeQueryDto, RulesBodyDto } from './rules.dto';

import type { RulesService } from './rules.service';

const ME = '11111111-1111-4111-8111-111111111111';

describe('RulesController', () => {
  it('serves the standard rules and the caller’s own default', async () => {
    const answer = { ruleConfig: DEFAULT_ROOM_RULES, custom: false };
    const service = {
      standard: jest.fn().mockReturnValue(DEFAULT_ROOM_RULES),
      defaultFor: jest.fn().mockResolvedValue(answer),
      saveDefault: jest.fn().mockResolvedValue({ ...answer, custom: true }),
      resetDefault: jest.fn().mockResolvedValue(answer),
    };
    const controller = new RulesController(service as unknown as RulesService);
    const principal = { userId: ME };
    const gameType = 'ESTIMATION' as const;
    const query = Object.assign(new GameTypeQueryDto(), { gameType });

    expect(controller.standard(query)).toBe(DEFAULT_ROOM_RULES);
    await expect(controller.getDefault(principal, query)).resolves.toEqual(answer);
    await expect(
      controller.saveDefault(
        principal,
        Object.assign(new RulesBodyDto(), { gameType, ruleConfig: DEFAULT_ROOM_RULES }),
      ),
    ).resolves.toEqual({ ...answer, custom: true });
    await expect(controller.resetDefault(principal, query)).resolves.toEqual(answer);
    expect(service.standard).toHaveBeenCalledWith(gameType);
    expect(service.defaultFor).toHaveBeenCalledWith(ME, gameType);
    expect(service.saveDefault).toHaveBeenCalledWith(ME, gameType, DEFAULT_ROOM_RULES);
    expect(service.resetDefault).toHaveBeenCalledWith(ME, gameType);
  });
});
