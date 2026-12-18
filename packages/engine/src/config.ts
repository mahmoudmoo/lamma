import { EngineError } from './errors';

/**
 * Every ⚙️ house-rule value of GAME_RULES in one object, so a house rule changes in one place.
 *
 * ⚠️ All defaults are the **DRAFT** values of GAME_RULES and await the product owner's confirmation
 * in **LAM-53** (house rules). Each field notes which open question of GAME_RULES it depends on.
 * LAM-54 only consumes the table/deal part (§1–§2); the call, estimation, play and scoring phases
 * read the rest in LAM-55+.
 */
export interface RuleConfig {
  /** §1 — rounds in a match. Awaits LAM-53 (open question 1: 18 or 13?). */
  readonly rounds: number;
  /** §3.1 — minimum call. Awaits LAM-53 (open question 2). */
  readonly minCall: number;
  /** §3.1 — maximum call (all 13 tricks). Fixed by the deck size, kept here for completeness. */
  readonly maxCall: number;
  /** §3.3 — whether Dash Call is allowed. Awaits LAM-53 (open question 2). */
  readonly dashCallEnabled: boolean;
  /** §3.3 — most Dash Calls per round. Awaits LAM-53 (open question 2). */
  readonly maxDashCallsPerRound: number;
  /** §3.6 — what happens when all four pass. Awaits LAM-53 (open question 4). */
  readonly allPass: 'redeal' | 'dealerMustCall';
  /** §5.4 — turn timer in milliseconds before the seat's bot plays. Draft value, awaits LAM-53. */
  readonly turnTimeoutMs: number;
  /** §6 — scoring table. Every number awaits LAM-53 (open question 3). */
  readonly scoring: ScoringConfig;
}

/** GAME_RULES §6 — scoring numbers (all awaiting LAM-53, open question 3). */
export interface ScoringConfig {
  /** Made it exactly: `+ (exactBase + e)`. */
  readonly exactBase: number;
  /** Caller made it / missed: `+` / `−` this extra. */
  readonly callerBonus: number;
  /** With made it / missed: `+` / `−` this extra. */
  readonly withBonus: number;
  /** Dash made in an Under round. */
  readonly dashMadeUnder: number;
  /** Dash made in an Over round. */
  readonly dashMadeOver: number;
  /** Dash missed: `−` this per trick taken … */
  readonly dashMissPerTrick: number;
  /** … capped at `−` this. */
  readonly dashMissCap: number;
  /** Dash Call made / missed: `+` / `−` this. */
  readonly dashCall: number;
  /** Only one player made it: `+` this extra. */
  readonly onlyWinnerBonus: number;
  /** Only one player missed: `−` this extra. */
  readonly onlyLoserPenalty: number;
  /** A call of at least this many tricks doubles the Caller rows. */
  readonly bigCallThreshold: number;
  /** Multiplier for the Caller rows of a big call. */
  readonly bigCallMultiplier: number;
}

/** GAME_RULES ⚙️ draft defaults — see {@link RuleConfig}; all await LAM-53. */
export const DEFAULT_RULE_CONFIG: RuleConfig = Object.freeze({
  rounds: 18,
  minCall: 4,
  maxCall: 13,
  dashCallEnabled: true,
  maxDashCallsPerRound: 2,
  allPass: 'redeal',
  turnTimeoutMs: 30_000,
  scoring: Object.freeze({
    exactBase: 10,
    callerBonus: 10,
    withBonus: 10,
    dashMadeUnder: 33,
    dashMadeOver: 23,
    dashMissPerTrick: 10,
    dashMissCap: 33,
    dashCall: 50,
    onlyWinnerBonus: 10,
    onlyLoserPenalty: 10,
    bigCallThreshold: 8,
    bigCallMultiplier: 2,
  }),
});

/** Overrides accepted by {@link resolveRuleConfig}: any subset, scoring included. */
export type RuleConfigOverrides = Partial<Omit<RuleConfig, 'scoring'>> & {
  readonly scoring?: Partial<ScoringConfig>;
};

function assertIntIn(name: string, value: number, min: number, max: number): void {
  if (!Number.isInteger(value) || value < min || value > max) {
    throw new EngineError(
      'INVALID_RULE_CONFIG',
      `${name} must be an integer in [${min}, ${max}], got ${value}`,
    );
  }
}

/**
 * Merges overrides onto the defaults and validates the result, so a bad room setting fails when the
 * room is created rather than in the middle of a round. Returns a frozen object.
 */
export function resolveRuleConfig(overrides: RuleConfigOverrides = {}): RuleConfig {
  const config: RuleConfig = {
    ...DEFAULT_RULE_CONFIG,
    ...overrides,
    scoring: { ...DEFAULT_RULE_CONFIG.scoring, ...overrides.scoring },
  };
  assertIntIn('rounds', config.rounds, 1, 52);
  assertIntIn('maxCall', config.maxCall, 1, 13);
  assertIntIn('minCall', config.minCall, 1, config.maxCall);
  assertIntIn('maxDashCallsPerRound', config.maxDashCallsPerRound, 0, 3);
  assertIntIn('turnTimeoutMs', config.turnTimeoutMs, 1_000, 300_000);
  // Booleans and enums are checked by the type system here; untyped input (room settings from a
  // client) is validated with Zod at the API boundary before it reaches the engine.
  for (const [name, value] of Object.entries(config.scoring) as [string, number][]) {
    assertIntIn(`scoring.${name}`, value, 0, 1_000);
  }
  assertIntIn('scoring.bigCallThreshold', config.scoring.bigCallThreshold, 1, 14);
  return Object.freeze({ ...config, scoring: Object.freeze(config.scoring) });
}
