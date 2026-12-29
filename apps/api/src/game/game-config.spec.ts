import { GAME_TYPES, resolveRuleConfig, resolveTarneebRuleConfig } from '@lamma/engine';
import {
  DEFAULT_ROOM_RULES,
  DEFAULT_TARNEEB_RULES,
  GameTypeSchema,
  standardRulesFor,
} from '@lamma/shared';

import { GameType as StoredGameType } from '../generated/prisma/client';
import { gameConfigOf, ruleConfigOf, tarneebRuleConfigOf } from './game-config';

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

describe('tarneebRuleConfigOf', () => {
  it('turns a room rules row into the engine config', () => {
    expect(
      tarneebRuleConfigOf({
        ...DEFAULT_TARNEEB_RULES,
        targetScore: 41,
        minBid: 6,
        turnSeconds: 15,
        scoring: { kabootMade: 52, kabootMissed: 13 },
      }),
    ).toEqual({
      ...resolveTarneebRuleConfig(),
      targetScore: 41,
      minBid: 6,
      turnTimeoutMs: 15_000,
      scoring: { kabootMade: 52, kabootMissed: 13 },
    });
  });
});

describe('gameConfigOf', () => {
  it('has a config for every game, which engine, contracts and database agree on', () => {
    expect(GameTypeSchema.options).toEqual(GAME_TYPES);
    expect(Object.values(StoredGameType)).toEqual(GAME_TYPES);
    for (const type of GameTypeSchema.options) {
      expect(() => gameConfigOf(type, standardRulesFor(type))).not.toThrow();
    }
  });

  it('translates the rules of the room with those of its game', () => {
    expect(gameConfigOf('ESTIMATION', { ...DEFAULT_ROOM_RULES })).toEqual(resolveRuleConfig());
    expect(gameConfigOf('TARNEEB', { ...DEFAULT_TARNEEB_RULES })).toEqual(
      resolveTarneebRuleConfig(),
    );
    expect(() => gameConfigOf('ESTIMATION', { ...DEFAULT_TARNEEB_RULES })).toThrow();
    expect(() => gameConfigOf('TARNEEB', { ...DEFAULT_ROOM_RULES })).toThrow();
  });
});
