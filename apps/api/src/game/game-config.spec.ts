import { resolveRuleConfig } from '@lamma/engine';
import { DEFAULT_ROOM_RULES } from '@lamma/shared';

import { gameConfigOf, ruleConfigOf } from './game-config';

describe('ruleConfigOf', () => {
  it('turns a room rules row into the engine config', () => {
    expect(
      ruleConfigOf({
        ...DEFAULT_ROOM_RULES,
        rounds: 5,
        turnSeconds: 15,
        allPass: 'dealerMustCall',
        riskRule: false,
        scoring: { ...DEFAULT_ROOM_RULES.scoring, exactBase: 20, bigCallMultiplier: 3 },
      }),
    ).toMatchObject({
      rounds: 5,
      minCall: 4,
      dashCallEnabled: true,
      maxDashCallsPerRound: 2,
      allPass: 'dealerMustCall',
      riskRule: false,
      turnTimeoutMs: 15_000,
      scoring: { exactBase: 20, callerBonus: 10, bigCallMultiplier: 3 },
    });
    // Rules stored before LAM-68 keep the standard values for what they don't name.
    const { rounds, minCall, dashCall, maxDashCallsPerRound, turnSeconds } = DEFAULT_ROOM_RULES;
    const old = { rounds, minCall, dashCall, maxDashCallsPerRound, turnSeconds };
    expect(ruleConfigOf(old)).toMatchObject({ allPass: 'redeal', riskRule: true });
    expect(() => ruleConfigOf({})).toThrow();
  });
});

describe('gameConfigOf', () => {
  it('translates the rules of the room with those of its game', () => {
    expect(gameConfigOf('ESTIMATION', { ...DEFAULT_ROOM_RULES })).toEqual(resolveRuleConfig());
    expect(() => gameConfigOf('ESTIMATION', { target: 31 })).toThrow();
  });
});
