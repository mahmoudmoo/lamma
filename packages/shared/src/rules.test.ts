import {
  DEFAULT_ROOM_RULES,
  DefaultRulesSchema,
  MAX_ROUNDS,
  RoomRulesSchema,
  RulesBodySchema,
  STANDARD_SCORING_RULES,
  ScoringRulesSchema,
  TURN_SECONDS_OPTIONS,
  type RoomRules,
} from './rules';

const withRule = (change: Record<string, unknown>): unknown => ({
  ...DEFAULT_ROOM_RULES,
  ...change,
});
const withScoring = (change: Record<string, unknown>): unknown =>
  withRule({ scoring: { ...STANDARD_SCORING_RULES, ...change } });

describe('house rules (LAM-68)', () => {
  it('holds the standard rules confirmed in LAM-53, frozen', () => {
    expect(RoomRulesSchema.parse(DEFAULT_ROOM_RULES)).toEqual({
      rounds: 18,
      minCall: 4,
      dashCall: true,
      maxDashCallsPerRound: 2,
      turnSeconds: 30,
      allPass: 'redeal',
      riskRule: true,
      scoring: {
        exactBase: 10,
        callerBonus: 10,
        withBonus: 10,
        dashMadeUnder: 33,
        dashMadeOver: 23,
        dashMissedUnder: 33,
        dashMissedOver: 23,
        dashCall: 50,
        onlyWinnerBonus: 10,
        onlyLoserPenalty: 10,
        bigCallThreshold: 8,
        bigCallMultiplier: 2,
      },
    });
    expect(Object.isFrozen(DEFAULT_ROOM_RULES)).toBe(true);
    expect(Object.isFrozen(STANDARD_SCORING_RULES)).toBe(true);
    expect(TURN_SECONDS_OPTIONS).toEqual([15, 30, 45, 60]);
    expect(MAX_ROUNDS).toBe(30);
  });

  it('reads rules stored before LAM-68, filling the new fields with the standard values', () => {
    const old = {
      rounds: 9,
      minCall: 5,
      dashCall: false,
      maxDashCallsPerRound: 1,
      turnSeconds: 45 as const,
    };
    expect(RoomRulesSchema.parse(old)).toEqual<RoomRules>({
      ...old,
      allPass: 'redeal',
      riskRule: true,
      scoring: STANDARD_SCORING_RULES,
    });
  });

  it('accepts every edge of every range', () => {
    for (const rules of [
      withRule({ rounds: 1, minCall: 3, maxDashCallsPerRound: 1, turnSeconds: 15 }),
      withRule({ rounds: 30, minCall: 6, maxDashCallsPerRound: 3, turnSeconds: 60 }),
      withRule({ allPass: 'dealerMustCall', riskRule: false, dashCall: false }),
      withScoring({ exactBase: 0, dashCall: 1000, bigCallThreshold: 1, bigCallMultiplier: 1 }),
      withScoring({ bigCallThreshold: 13, bigCallMultiplier: 4 }),
    ]) {
      expect(RoomRulesSchema.safeParse(rules).success).toBe(true);
    }
  });

  it.each<[string, unknown]>([
    ['0 rounds', withRule({ rounds: 0 })],
    ['31 rounds', withRule({ rounds: 31 })],
    ['a fractional round count', withRule({ rounds: 9.5 })],
    ['a minimum call of 2', withRule({ minCall: 2 })],
    ['a minimum call of 7', withRule({ minCall: 7 })],
    ['no Dash Calls allowed per round', withRule({ maxDashCallsPerRound: 0 })],
    ['four Dash Calls per round', withRule({ maxDashCallsPerRound: 4 })],
    ['a 20 s timer', withRule({ turnSeconds: 20 })],
    ['an unknown all-pass rule', withRule({ allPass: 'skip' })],
    ['a risk rule that is not a boolean', withRule({ riskRule: 'yes' })],
    ['negative points', withScoring({ exactBase: -1 })],
    ['more than 1000 points', withScoring({ dashCall: 1001 })],
    ['a big call of 14', withScoring({ bigCallThreshold: 14 })],
    ['a big call of 0', withScoring({ bigCallThreshold: 0 })],
    ['a multiplier of 5', withScoring({ bigCallMultiplier: 5 })],
    ['a scoring table with a missing number', withRule({ scoring: { exactBase: 10 } })],
  ])('refuses %s', (_, rules) => {
    expect(RoomRulesSchema.safeParse(rules).success).toBe(false);
  });

  it('wraps the rules for the API, and drops unknown fields', () => {
    expect(
      RulesBodySchema.parse({ ruleConfig: { ...DEFAULT_ROOM_RULES, cheat: true } }).ruleConfig,
    ).toEqual(DEFAULT_ROOM_RULES);
    expect(RulesBodySchema.safeParse({}).success).toBe(false);
    expect(ScoringRulesSchema.parse(STANDARD_SCORING_RULES)).toEqual(STANDARD_SCORING_RULES);
    expect(DefaultRulesSchema.parse({ ruleConfig: DEFAULT_ROOM_RULES, custom: false })).toEqual({
      ruleConfig: DEFAULT_ROOM_RULES,
      custom: false,
    });
  });
});
