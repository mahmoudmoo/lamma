import { z } from 'zod';

import { RequestedGameTypeSchema, type GameType } from './games';

/** GAME_RULES §5.4 — the turn timers a host can pick. */
export const TURN_SECONDS_OPTIONS = [15, 30, 45, 60] as const;

/** GAME_RULES §1 — most rounds a host can set for one match. */
export const MAX_ROUNDS = 30;

/** A scoring number: a whole number of points the table can read at a glance. */
const points = z.number().int().min(0).max(1000);

/** GAME_RULES §6 — every scoring number, as the host edits them (LAM-68). */
export const ScoringRulesSchema = z.object({
  /** Made it exactly: `+ (exactBase + e)`. */
  exactBase: points,
  /** Caller made it / missed: `+` / `−` this extra. */
  callerBonus: points,
  /** With made it / missed: `+` / `−` this extra. */
  withBonus: points,
  dashMadeUnder: points,
  dashMadeOver: points,
  dashMissedUnder: points,
  dashMissedOver: points,
  /** Dash Call made / missed: `+` / `−` this. */
  dashCall: points,
  /** Only one player made it: `+` this extra. */
  onlyWinnerBonus: points,
  /** Only one player missed: `−` this extra. */
  onlyLoserPenalty: points,
  /** A call of at least this many tricks multiplies the Caller rows. */
  bigCallThreshold: z.number().int().min(1).max(13),
  bigCallMultiplier: z.number().int().min(1).max(4),
});
export type ScoringRules = z.infer<typeof ScoringRulesSchema>;

/** GAME_RULES §6 — the confirmed scoring table (LAM-53). */
export const STANDARD_SCORING_RULES: ScoringRules = Object.freeze({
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

/**
 * The ⚙️ house rules an Estimation room plays with (LAM-68). The host edits them in the lobby; a match keeps the
 * rules it started with. Rules stored before LAM-68 had only the first five fields, so the others
 * fall back to the standard values when they are missing.
 */
export const RoomRulesSchema = z.object({
  /** §1 — rounds in a match. */
  rounds: z.number().int().min(1).max(MAX_ROUNDS),
  /** §3.1 — the lowest call. */
  minCall: z.number().int().min(3).max(6),
  /** §3.3 — whether a player may Dash Call. */
  dashCall: z.boolean(),
  /**
   * §3.3 — most Dash Calls in one round. At most 3: a fourth would leave nobody to call, which
   * plays out as everyone passing.
   */
  maxDashCallsPerRound: z.number().int().min(1).max(3),
  /** §5.4 — seconds per turn before the seat's bot plays. */
  turnSeconds: z.literal(TURN_SECONDS_OPTIONS),
  /** §3.6 — when all four pass: deal again, or the dealer has to call. */
  allPass: z.enum(['redeal', 'dealerMustCall']).default('redeal'),
  /** §4.4 — the last estimate may not bring the total to 13. */
  riskRule: z.boolean().default(true),
  scoring: ScoringRulesSchema.default(STANDARD_SCORING_RULES),
});
export type RoomRules = z.infer<typeof RoomRulesSchema>;

/** The standard Estimation rules confirmed for Lamma in LAM-53 (`GET /rules/standard`). */
export const DEFAULT_ROOM_RULES: RoomRules = Object.freeze({
  rounds: 18,
  minCall: 4,
  dashCall: true,
  maxDashCallsPerRound: 2,
  turnSeconds: 30,
  allPass: 'redeal',
  riskRule: true,
  scoring: STANDARD_SCORING_RULES,
});

/** TARNEEB_RULES §7 — the target scores a host can set. */
export const MIN_TARNEEB_TARGET = 10;
export const MAX_TARNEEB_TARGET = 100;

/**
 * The ⚙️ house rules a Tarneeb room plays with (LAM-74). Nothing here has a fallback: these rules
 * have been complete since the first Tarneeb room, so a missing one means rules of another game. A
 * rule with one confirmed option (TARNEEB_RULES §9) allows only that one.
 */
export const TarneebRulesSchema = z.object({
  /** §7 — the match ends after the round in which a team reaches this total. */
  targetScore: z.number().int().min(MIN_TARNEEB_TARGET).max(MAX_TARNEEB_TARGET),
  /** §3.1 — the lowest bid. */
  minBid: z.number().int().min(5).max(9),
  /** §5.6 — seconds per turn before the seat's bot plays. */
  turnSeconds: z.literal(TURN_SECONDS_OPTIONS),
  /** §3.6 — when all four pass: the next dealer deals again. */
  allPass: z.literal('redeal'),
  /** §4.2 — whether Sans (no trump) may be bid. */
  sansAllowed: z.literal(false),
  /** §5.1 — what the Buyer may lead the first trick with. */
  firstLead: z.literal('anyCard'),
  /** §6 — the scores that are not simply a number of tricks. */
  scoring: z.object({
    /** Bid 13 and made it: `+` this. */
    kabootMade: points.min(1),
    /** Bid 13 and missed: `−` this. */
    kabootMissed: points,
  }),
});
export type TarneebRules = z.infer<typeof TarneebRulesSchema>;

/** The standard Tarneeb rules, confirmed on 2026-12-29 (TARNEEB_RULES §9). */
export const DEFAULT_TARNEEB_RULES: TarneebRules = Object.freeze({
  targetScore: 31,
  minBid: 7,
  turnSeconds: 30,
  allPass: 'redeal',
  sansAllowed: false,
  firstLead: 'anyCard',
  scoring: Object.freeze({ kabootMade: 26, kabootMissed: 26 }),
});

/**
 * The ⚙️ house rules a Trix room plays with (LAM-95, TRIX_RULES.md). Nothing here has a fallback,
 * for the same reason as Tarneeb's.
 */
export const TrixRulesSchema = z.object({
  /** §7 — Trix Complex: each kingdom is the combined game and Trix (8 rounds, not 20). */
  complex: z.boolean(),
  /** §6 — whether the K♥ and the queens may be doubled. */
  doubling: z.boolean(),
  /** §9 — seconds per turn before the seat's bot moves. */
  turnSeconds: z.literal(TURN_SECONDS_OPTIONS),
});
export type TrixRules = z.infer<typeof TrixRulesSchema>;

/** The standard Trix rules, confirmed on 2027-01-01: solo Trix, with doubling. */
export const DEFAULT_TRIX_RULES: TrixRules = Object.freeze({
  complex: false,
  doubling: true,
  turnSeconds: 30,
});

/** The house rules each game is played by. */
interface RulesOfGame {
  ESTIMATION: RoomRules;
  TARNEEB: TarneebRules;
  TRIX: TrixRules;
}

/** The house rules of any one game. */
export type GameRules = RulesOfGame[GameType];

/** Per game: a {@link GameType} without a schema or standard rules does not compile. */
const RULES_SCHEMAS: { readonly [G in GameType]: z.ZodType<RulesOfGame[G]> } = {
  ESTIMATION: RoomRulesSchema,
  TARNEEB: TarneebRulesSchema,
  TRIX: TrixRulesSchema,
};
const STANDARD_RULES: { readonly [G in GameType]: RulesOfGame[G] } = {
  ESTIMATION: DEFAULT_ROOM_RULES,
  TARNEEB: DEFAULT_TARNEEB_RULES,
  TRIX: DEFAULT_TRIX_RULES,
};

/** What validates the house rules of a room (or a saved default) that plays `gameType`. */
export function rulesSchemaFor(gameType: GameType): z.ZodType<GameRules> {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return RULES_SCHEMAS[gameType];
}

/** The rules `gameType` is played by unless the host changes them. */
export function standardRulesFor(gameType: GameType): GameRules {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return STANDARD_RULES[gameType];
}

/** `PUT /me/default-rules` body: `ruleConfig` must be rules of the game it names. */
export const RulesBodySchema = z
  .object({ gameType: RequestedGameTypeSchema, ruleConfig: z.unknown() })
  .transform(({ gameType, ruleConfig }, ctx) => {
    const rules = rulesSchemaFor(gameType).safeParse(ruleConfig);
    if (rules.success) return { gameType, ruleConfig: rules.data };
    for (const { path, message } of rules.error.issues) {
      ctx.addIssue({ code: 'custom', path: ['ruleConfig', ...path], message });
    }
    return z.NEVER;
  });
export type RulesBody = z.infer<typeof RulesBodySchema>;

/**
 * `room:setRules` payload. The room knows its game, so the server checks `ruleConfig` with
 * {@link rulesSchemaFor} once it has read the room; here it only has to be an object.
 */
export const RoomSetRulesPayloadSchema = z.object({
  ruleConfig: z.record(z.string(), z.unknown()),
});

/**
 * `GET` and `PUT /me/default-rules` answer: the rules the caller's new rooms start with, and
 * whether they are their own (false: the standard rules).
 */
export const DefaultRulesSchema = z.object({
  /** Rules of the game that was asked for; no rules fit both schemas. */
  ruleConfig: z.union([RoomRulesSchema, TarneebRulesSchema, TrixRulesSchema]),
  custom: z.boolean(),
});
export type DefaultRules = z.infer<typeof DefaultRulesSchema>;
