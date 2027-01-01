import { expectEngineError } from '../test-utils';
import {
  DEFAULT_TRIX_RULE_CONFIG,
  resolveTrixRuleConfig,
  type TrixRuleConfigOverrides,
} from './config';
import { kingdomContracts } from './contracts';

describe('Trix house rules', () => {
  it('defaults to solo Trix with doubling and a 30 s timer', () => {
    expect(resolveTrixRuleConfig()).toEqual({
      complex: false,
      doubling: true,
      turnTimeoutMs: 30_000,
    });
    expect(Object.isFrozen(resolveTrixRuleConfig({ complex: true }))).toBe(true);
    expect(kingdomContracts(DEFAULT_TRIX_RULE_CONFIG)).toHaveLength(5);
    expect(kingdomContracts(resolveTrixRuleConfig({ complex: true }))).toEqual(['COMPLEX', 'TRIX']);
  });

  it.each([
    [{ rounds: 18 }],
    [{ complex: 'yes' }],
    [{ doubling: 1 }],
    [{ turnTimeoutMs: 500 }],
    [{ turnTimeoutMs: 1.5e3 + 0.5 }],
  ])('refuses %j', (overrides) => {
    expectEngineError(
      () => resolveTrixRuleConfig(overrides as unknown as TrixRuleConfigOverrides),
      'INVALID_RULE_CONFIG',
    );
  });
});
