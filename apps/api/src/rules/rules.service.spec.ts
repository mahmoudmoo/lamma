import { HttpException, Logger } from '@nestjs/common';

import { DEFAULT_ROOM_RULES } from '@lamma/shared';

import { RulesService } from './rules.service';

import type { RulesRepository } from './rules.repository';

const ME = '11111111-1111-4111-8111-111111111111';
const NINE = { ...DEFAULT_ROOM_RULES, rounds: 9, riskRule: false };

function setup() {
  const repository = {
    defaultOf: jest.fn().mockResolvedValue(null),
    saveDefault: jest.fn().mockResolvedValue(true),
  };
  return { repository, service: new RulesService(repository as unknown as RulesRepository) };
}

async function statusOf(promise: Promise<unknown>): Promise<number> {
  try {
    await promise;
  } catch (error) {
    if (error instanceof HttpException) return error.getStatus();
    throw error;
  }
  throw new Error('expected a rejection');
}

afterEach(() => {
  jest.restoreAllMocks();
});

describe('RulesService', () => {
  it('serves the standard rules', () => {
    expect(setup().service.standard('ESTIMATION')).toBe(DEFAULT_ROOM_RULES);
  });

  it("gives a player's saved default, else the standard rules", async () => {
    const { repository, service } = setup();
    repository.defaultOf.mockResolvedValueOnce(NINE);

    await expect(service.defaultFor(ME, 'ESTIMATION')).resolves.toEqual({
      ruleConfig: NINE,
      custom: true,
    });
    await expect(service.defaultFor(ME, 'ESTIMATION')).resolves.toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });
  });

  it('falls back to the standard rules when a saved default no longer validates', async () => {
    const { repository, service } = setup();
    const warn = jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    repository.defaultOf.mockResolvedValueOnce({ ...NINE, rounds: 99 });

    await expect(service.defaultFor(ME, 'ESTIMATION')).resolves.toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });
    expect(warn).toHaveBeenCalledWith(
      { userId: ME, gameType: 'ESTIMATION' },
      expect.any(String) as unknown,
    );
  });

  it('saves and resets the default', async () => {
    const { repository, service } = setup();

    await expect(service.saveDefault(ME, 'ESTIMATION', NINE)).resolves.toEqual({
      ruleConfig: NINE,
      custom: true,
    });
    await expect(service.resetDefault(ME, 'ESTIMATION')).resolves.toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });
    expect(repository.saveDefault).toHaveBeenNthCalledWith(1, ME, 'ESTIMATION', NINE);
    expect(repository.saveDefault).toHaveBeenNthCalledWith(2, ME, 'ESTIMATION', null);
  });

  it('401 when the account no longer exists', async () => {
    const { repository, service } = setup();
    repository.defaultOf.mockResolvedValueOnce(undefined);
    repository.saveDefault.mockResolvedValue(false);

    await expect(statusOf(service.defaultFor(ME, 'ESTIMATION'))).resolves.toBe(401);
    await expect(statusOf(service.saveDefault(ME, 'ESTIMATION', NINE))).resolves.toBe(401);
    await expect(statusOf(service.resetDefault(ME, 'ESTIMATION'))).resolves.toBe(401);
  });
});
