import { expectEngineError } from '../test-utils';
import {
  DEFAULT_TARNEEB_RULE_CONFIG,
  resolveTarneebRuleConfig,
  type TarneebRuleConfigOverrides,
} from './config';

describe('TARNEEB_RULES ⚙️ and §9 — the confirmed house rules', () => {
  it('holds every configurable value, with the confirmed defaults', () => {
    expect(resolveTarneebRuleConfig()).toEqual({
      minBid: 7, // §3.1
      allPass: 'redeal', // §3.6
      sansAllowed: false, // §4.2
      firstLead: 'anyCard', // §5.1
      turnTimeoutMs: 30_000, // §5.6
      scoring: { kabootMade: 26, kabootMissed: 26 }, // §6
      targetScore: 31, // §7
    });
  });

  it('merges overrides, scoring included, into a frozen config', () => {
    const config = resolveTarneebRuleConfig({ targetScore: 41, scoring: { kabootMade: 30 } });
    expect(config).toEqual({
      ...DEFAULT_TARNEEB_RULE_CONFIG,
      targetScore: 41,
      scoring: { kabootMade: 30, kabootMissed: 26 },
    });
    expect(Object.isFrozen(config)).toBe(true);
    expect(Object.isFrozen(config.scoring)).toBe(true);
  });

  it.each<[string, unknown]>([
    ['a minimum bid of 0', { minBid: 0 }],
    ['a minimum bid above 13', { minBid: 14 }],
    ['a fractional minimum bid', { minBid: 7.5 }],
    ['a timer under a second', { turnTimeoutMs: 999 }],
    ['a target of 0', { targetScore: 0 }],
    ['a negative kaboot', { scoring: { kabootMade: -26 } }],
    ['a kaboot that is not a number', { scoring: { kabootMissed: '26' } }],
    ['Sans', { sansAllowed: true }],
    ['a dealer who must bid', { allPass: 'dealerMustCall' }],
    ['a forced first lead', { firstLead: 'trump' }],
    ['a rule of another game', { rounds: 18 }],
    ['an unknown scoring rule', { scoring: { dashCall: 50 } }],
  ])('refuses %s', (_, overrides) => {
    expectEngineError(
      () => resolveTarneebRuleConfig(overrides as TarneebRuleConfigOverrides),
      'INVALID_RULE_CONFIG',
    );
  });
});
