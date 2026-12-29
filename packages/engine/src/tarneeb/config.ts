import { HAND_SIZE } from '../core/cards';
import { EngineError } from '../core/errors';

/**
 * Every ⚙️ house-rule value of TARNEEB_RULES in one object, so a house rule changes in one place.
 * The defaults were confirmed by the product owner on 2026-12-29 (§9). A rule with one confirmed
 * option has that option as its type: another one needs new code, not only a new setting.
 */
export interface TarneebRuleConfig {
  /** §3.1 — minimum bid. */
  readonly minBid: number;
  /** §3.6 — what happens when all four pass: the next dealer deals again and nobody scores. */
  readonly allPass: 'redeal';
  /** §4.2 — whether Sans (no trump) may be bid. */
  readonly sansAllowed: false;
  /** §5.1 — what the Buyer may lead the first trick with. */
  readonly firstLead: 'anyCard';
  /** §5.6 — timer of a bid and of a card, in milliseconds, before the seat's bot acts. */
  readonly turnTimeoutMs: number;
  /** §6 — the scores that are not simply a number of tricks. */
  readonly scoring: TarneebScoringConfig;
  /** §7 — the match ends after the round in which a team reaches this total. */
  readonly targetScore: number;
}

/** TARNEEB_RULES §6 — the two rows for a bid of 13. */
export interface TarneebScoringConfig {
  /** Bid 13 and made it: `+` this. */
  readonly kabootMade: number;
  /** Bid 13 and missed: `−` this. */
  readonly kabootMissed: number;
}

/** TARNEEB_RULES ⚙️ confirmed house rules — see {@link TarneebRuleConfig}. */
export const DEFAULT_TARNEEB_RULE_CONFIG: TarneebRuleConfig = Object.freeze({
  minBid: 7,
  allPass: 'redeal',
  sansAllowed: false,
  firstLead: 'anyCard',
  turnTimeoutMs: 30_000,
  scoring: Object.freeze({ kabootMade: 26, kabootMissed: 26 }),
  targetScore: 31,
});

/** Overrides accepted by {@link resolveTarneebRuleConfig}: any subset, scoring included. */
export type TarneebRuleConfigOverrides = Partial<Omit<TarneebRuleConfig, 'scoring'>> & {
  readonly scoring?: Partial<TarneebScoringConfig>;
};

function invalid(message: string): never {
  throw new EngineError('INVALID_RULE_CONFIG', message);
}

function assertIntIn(name: string, value: number, min: number, max: number): void {
  if (!Number.isInteger(value) || value < min || value > max) {
    invalid(`${name} must be an integer in [${min}, ${max}], got ${value}`);
  }
}

function assertKnownKeys(name: string, value: object, known: object): void {
  const unknown = Object.keys(value).find((key) => !Object.hasOwn(known, key));
  if (unknown !== undefined) invalid(`${name} has no rule "${unknown}"`);
}

/**
 * Merges overrides onto the defaults and validates the result. Returns a frozen object.
 * @throws EngineError `INVALID_RULE_CONFIG` for a value Tarneeb can't be played with, and for a rule
 * it does not have: another game's rules must not start a match that quietly ignores them.
 */
export function resolveTarneebRuleConfig(
  overrides: TarneebRuleConfigOverrides = {},
): TarneebRuleConfig {
  const defaults = DEFAULT_TARNEEB_RULE_CONFIG;
  const config: TarneebRuleConfig = {
    ...defaults,
    ...overrides,
    scoring: { ...defaults.scoring, ...overrides.scoring },
  };
  assertKnownKeys('Tarneeb', config, defaults);
  assertKnownKeys('Tarneeb scoring', config.scoring, defaults.scoring);
  assertIntIn('minBid', config.minBid, 1, HAND_SIZE);
  assertIntIn('turnTimeoutMs', config.turnTimeoutMs, 1_000, 300_000);
  assertIntIn('scoring.kabootMade', config.scoring.kabootMade, 1, 1_000);
  assertIntIn('scoring.kabootMissed', config.scoring.kabootMissed, 0, 1_000);
  assertIntIn('targetScore', config.targetScore, 1, 1_000);
  // One confirmed option each; checked here because through the registry a config is untyped.
  const untyped: Readonly<Record<string, unknown>> = { ...config };
  if (
    untyped.allPass !== defaults.allPass ||
    untyped.sansAllowed !== defaults.sansAllowed ||
    untyped.firstLead !== defaults.firstLead
  ) {
    invalid('allPass, sansAllowed and firstLead have only their confirmed value');
  }
  return Object.freeze({ ...config, scoring: Object.freeze(config.scoring) });
}
