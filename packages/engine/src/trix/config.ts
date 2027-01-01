import { EngineError } from '../core/errors';

/**
 * Every ⚙️ house-rule value of TRIX_RULES in one object. Confirmed by the product owner on 2027-01-01.
 * A rule with one confirmed option has that option as its type: another needs new code.
 */
export interface TrixRuleConfig {
  /** §7 — Trix Complex: two games per kingdom (Complex and Trix) instead of five. */
  readonly complex: boolean;
  /** §6 — whether the K♥ and the queens may be doubled. */
  readonly doubling: boolean;
  /** §9 — timer of every move, in milliseconds, before the seat's bot acts. */
  readonly turnTimeoutMs: number;
}

/** TRIX_RULES ⚙️ confirmed house rules — see {@link TrixRuleConfig}. */
export const DEFAULT_TRIX_RULE_CONFIG: TrixRuleConfig = Object.freeze({
  complex: false,
  doubling: true,
  turnTimeoutMs: 30_000,
});

/** Overrides accepted by {@link resolveTrixRuleConfig}: any subset. */
export type TrixRuleConfigOverrides = Partial<TrixRuleConfig>;

function invalid(message: string): never {
  throw new EngineError('INVALID_RULE_CONFIG', message);
}

/**
 * Merges overrides onto the defaults and validates the result. Returns a frozen object.
 * @throws EngineError `INVALID_RULE_CONFIG` for a value Trix can't be played with, and for a rule it
 * does not have: another game's rules must not start a match that quietly ignores them.
 */
export function resolveTrixRuleConfig(overrides: TrixRuleConfigOverrides = {}): TrixRuleConfig {
  const config: TrixRuleConfig = { ...DEFAULT_TRIX_RULE_CONFIG, ...overrides };
  const unknown = Object.keys(config).find((key) => !Object.hasOwn(DEFAULT_TRIX_RULE_CONFIG, key));
  if (unknown !== undefined) invalid(`Trix has no rule "${unknown}"`);
  // Checked at run time: through the registry a config is untyped.
  const untyped: Readonly<Record<string, unknown>> = { ...config };
  if (typeof untyped.complex !== 'boolean') invalid('complex must be true or false');
  if (typeof untyped.doubling !== 'boolean') invalid('doubling must be true or false');
  const timeout = config.turnTimeoutMs;
  if (!Number.isInteger(timeout) || timeout < 1_000 || timeout > 300_000) {
    invalid(`turnTimeoutMs must be an integer in [1000, 300000], got ${String(timeout)}`);
  }
  return Object.freeze(config);
}
