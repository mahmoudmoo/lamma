import { EngineError } from '../core/errors';

/**
 * Every ⚙️ house-rule value of GAME_RULES in one object, so a house rule changes in one place.
 *
 * The defaults are the house rules **confirmed by the product owner in LAM-53** (GAME_RULES, status
 * CONFIRMED, 2026-12-18). A host can change them per room (LAM-68); a match keeps the rules it
 * started with in its snapshot.
 * LAM-54 only consumes the table/deal part (§1–§2); the call, estimation, play and scoring phases
 * read the rest in LAM-55+.
 */
export interface RuleConfig {
  /** §1 — rounds in a match. */
  readonly rounds: number;
  /** §3.1 — minimum call. */
  readonly minCall: number;
  /** §3.1 — maximum call (all 13 tricks). Fixed by the deck size, kept here for completeness. */
  readonly maxCall: number;
  /** §3.3 — whether Dash Call is allowed. */
  readonly dashCallEnabled: boolean;
  /** §3.3 — most Dash Calls per round. */
  readonly maxDashCallsPerRound: number;
  /** §3.6 — what happens when all four pass. */
  readonly allPass: 'redeal' | 'dealerMustCall';
  /** §4.4 — whether the last estimate may not bring the total to 13 (the risk rule). */
  readonly riskRule: boolean;
  /** §5.4 — turn timer in milliseconds before the seat's bot plays. */
  readonly turnTimeoutMs: number;
  /** §6 — scoring table. */
  readonly scoring: ScoringConfig;
}

/** GAME_RULES §6 — scoring numbers (confirmed in LAM-53). */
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
  /** Dash missed in an Under round: `−` this (symmetric with {@link dashMadeUnder}). */
  readonly dashMissedUnder: number;
  /** Dash missed in an Over round: `−` this (symmetric with {@link dashMadeOver}). */
  readonly dashMissedOver: number;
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

/** GAME_RULES ⚙️ confirmed house rules (LAM-53) — see {@link RuleConfig}. */
export const DEFAULT_RULE_CONFIG: RuleConfig = Object.freeze({
  rounds: 18,
  minCall: 4,
  maxCall: 13,
  dashCallEnabled: true,
  maxDashCallsPerRound: 2,
  allPass: 'redeal',
  riskRule: true,
  turnTimeoutMs: 30_000,
  scoring: Object.freeze({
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
