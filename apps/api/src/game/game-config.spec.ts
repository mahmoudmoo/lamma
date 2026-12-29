import { GAME_TYPES, resolveRuleConfig, resolveTarneebRuleConfig } from '@lamma/engine';
import { DEFAULT_ROOM_RULES, GameTypeSchema, standardRulesFor } from '@lamma/shared';

import { GameType as StoredGameType } from '../generated/prisma/client';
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

/** In the engine, but not open to players yet: Tarneeb until LAM-74. */
const NOT_OPEN: readonly string[] = ['TARNEEB'];

describe('gameConfigOf', () => {
  it('has a config for every open game, which engine, contracts and database agree on', () => {
    const open = GAME_TYPES.filter((type) => !NOT_OPEN.includes(type));
    expect(GameTypeSchema.options).toEqual(open);
    expect(Object.values(StoredGameType)).toEqual(open);
    for (const type of GameTypeSchema.options) {
      expect(() => gameConfigOf(type, standardRulesFor(type))).not.toThrow();
    }
  });

  it('refuses to start a game that is not open yet, whatever its rules are', () => {
    expect(GAME_TYPES).toContain('TARNEEB');
    for (const rules of [{}, { ...DEFAULT_ROOM_RULES }, resolveTarneebRuleConfig()]) {
      expect(() => gameConfigOf('TARNEEB', rules)).toThrow('not open yet');
    }
  });

  it('translates the rules of the room with those of its game', () => {
    expect(gameConfigOf('ESTIMATION', { ...DEFAULT_ROOM_RULES })).toEqual(resolveRuleConfig());
    expect(() => gameConfigOf('ESTIMATION', { target: 31 })).toThrow();
  });
});
