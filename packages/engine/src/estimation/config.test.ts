import { expectEngineError } from '../test-utils';
import { DEFAULT_RULE_CONFIG, resolveRuleConfig, type RuleConfigOverrides } from './config';

describe('GAME_RULES ⚙️ — RuleConfig (confirmed defaults, LAM-53)', () => {
  it('holds exactly the confirmed values of GAME_RULES §1, §3, §5 and §6', () => {
    expect(DEFAULT_RULE_CONFIG).toMatchObject({
      rounds: 18,
      minCall: 4,
      maxCall: 13,
      dashCallEnabled: true,
      maxDashCallsPerRound: 2,
      allPass: 'redeal',
      riskRule: true,
      turnTimeoutMs: 30_000,
    });
    expect(Object.keys(DEFAULT_RULE_CONFIG).sort()).toEqual(
      [
        'rounds',
        'minCall',
        'maxCall',
        'dashCallEnabled',
        'maxDashCallsPerRound',
        'allPass',
        'riskRule',
        'turnTimeoutMs',
        'scoring',
      ].sort(),
    );
    expect(DEFAULT_RULE_CONFIG.scoring).toEqual({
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
    });
  });

  it('is frozen, so a room cannot mutate the shared defaults', () => {
    expect(Object.isFrozen(DEFAULT_RULE_CONFIG)).toBe(true);
    expect(Object.isFrozen(DEFAULT_RULE_CONFIG.scoring)).toBe(true);
  });

  it('returns the defaults when nothing is overridden', () => {
    expect(resolveRuleConfig()).toEqual(DEFAULT_RULE_CONFIG);
  });

  it('merges overrides, including partial scoring, and freezes the result', () => {
    const config = resolveRuleConfig({
      rounds: 13,
      dashCallEnabled: false,
      allPass: 'dealerMustCall',
      scoring: { dashMadeUnder: 25 },
    });
    expect(config.rounds).toBe(13);
    expect(config.dashCallEnabled).toBe(false);
    expect(config.allPass).toBe('dealerMustCall');
    expect(config.scoring.dashMadeUnder).toBe(25);
    expect(config.scoring.dashMadeOver).toBe(23);
    expect(Object.isFrozen(config)).toBe(true);
    expect(Object.isFrozen(config.scoring)).toBe(true);
  });

  it.each<[string, RuleConfigOverrides]>([
    ['zero rounds', { rounds: 0 }],
    ['fractional rounds', { rounds: 1.5 }],
    ['a minimum call above the maximum', { minCall: 9, maxCall: 8 }],
    ['a maximum call above 13', { maxCall: 14 }],
    ['four Dash Calls', { maxDashCallsPerRound: 4 }],
    ['a too-short turn timer', { turnTimeoutMs: 10 }],
    ['a negative score', { scoring: { dashCall: -50 } }],
    ['a big-call threshold of 0', { scoring: { bigCallThreshold: 0 } }],
  ])('rejects %s', (_name, overrides) => {
    expectEngineError(() => resolveRuleConfig(overrides), 'INVALID_RULE_CONFIG');
  });
});
