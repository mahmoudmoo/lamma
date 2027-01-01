import { z } from 'zod';

import { CardIdSchema, Hex32Schema } from './deck';
import { SeatSchema } from './rooms';

/**
 * Trix and Trix Complex on the wire (LAM-95): the moves, seat view and events of the engine's
 * `trixGame`, which is their source of truth. Rules: docs/TRIX_RULES.md.
 */

const perSeat = <T extends z.ZodType>(value: T) => z.tuple([value, value, value, value]);

/** TRIX_RULES §4, §7 — the games of a kingdom; `COMPLEX` is Trix Complex's combined game. */
export const TrixContractSchema = z.enum([
  'KING',
  'QUEENS',
  'DIAMONDS',
  'TRICKS',
  'TRIX',
  'COMPLEX',
]);
export type TrixContract = z.infer<typeof TrixContractSchema>;

/** TRIX_RULES §3–§8 — a move, mirrored from the engine's `TrixAction`. */
export const TrixActionSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('CHOOSE_CONTRACT'), contract: TrixContractSchema }),
  /** §6 — the cards a seat doubles; an empty list is an answer too. */
  z.object({ type: z.literal('DOUBLE'), cards: z.array(CardIdSchema).max(5) }),
  z.object({ type: z.literal('PLAY_CARD'), card: CardIdSchema }),
  /** §8.2 — only in Trix, with no card that fits. */
  z.object({ type: z.literal('PASS') }),
]);
export type TrixAction = z.infer<typeof TrixActionSchema>;

const TrixPhaseSchema = z.enum(['CHOOSING', 'DOUBLING', 'PLAYING', 'LAYOUT', 'ENDED']);
const TrickPlaySchema = z.object({ seat: SeatSchema, card: CardIdSchema });
/** §6 — a doubled card and who doubled it. Public from the moment it is doubled. */
export const TrixDoubleSchema = z.object({ seat: SeatSchema, card: CardIdSchema });
const RankingSchema = z.array(
  z.object({ seat: SeatSchema, total: z.number().int(), place: z.number().int().min(1).max(4) }),
);
/** §8.1 — a suit's row in the layout: the lowest and the highest rank on the table. */
const RowSchema = z.object({
  low: z.number().int().min(2).max(14),
  high: z.number().int().min(2).max(14),
});

/** The match's rules as the engine keeps them (`TrixRuleConfig`). */
const TrixConfigSchema = z.object({
  complex: z.boolean(),
  doubling: z.boolean(),
  turnTimeoutMs: z.number().int(),
});

/** §2 — the deck and salt of a finished deal. */
const DealRevealSchema = z.object({
  deckOrder: z.array(CardIdSchema).length(52),
  salt: Hex32Schema,
  commitment: Hex32Schema,
});

/**
 * `match:view` → `view`: a Trix match as one seat may see it. The only hand in it is `round.hand`,
 * the viewer's own.
 *
 * Threat: a field that would carry another hand or the live deck. Both objects are strict, so a
 * field nobody described here fails the tests that parse every view a socket receives.
 */
export const TrixMatchViewSchema = z.strictObject({
  config: TrixConfigSchema,
  status: z.enum(['IN_ROUND', 'BETWEEN_ROUNDS', 'ENDED']),
  roundNumber: z.number().int().min(1),
  /** §3.1 — the current kingdom, 1 to 4. */
  kingdom: z.number().int().min(1).max(4),
  dealer: SeatSchema,
  commitment: Hex32Schema,
  totals: perSeat(z.number().int()),
  /** Every scored round, with the reveal of its deal. */
  history: z.array(
    z.object({
      roundNumber: z.number().int().min(1),
      dealer: SeatSchema,
      king: SeatSchema,
      contract: TrixContractSchema,
      doubles: z.array(TrixDoubleSchema),
      scores: perSeat(z.number().int()),
      reveal: DealRevealSchema,
    }),
  ),
  /** §3.4 — one row per seat, best first; null until the match has ended. */
  ranking: RankingSchema.nullable(),
  round: z.strictObject({
    seat: SeatSchema,
    hand: z.array(CardIdSchema).max(13),
    config: TrixConfigSchema,
    dealer: SeatSchema,
    king: SeatSchema,
    /** The games of this kingdom played before this round. */
    played: z.array(TrixContractSchema),
    phase: TrixPhaseSchema,
    turn: SeatSchema.nullable(),
    contract: TrixContractSchema.nullable(),
    doubles: z.array(TrixDoubleSchema),
    /** §6.1 — the seats that have answered the doubling, in order. */
    answered: z.array(SeatSchema),
    handSizes: perSeat(z.number().int().min(0).max(13)),
    currentTrick: z.array(TrickPlaySchema),
    completedTricks: z.array(z.object({ plays: z.array(TrickPlaySchema), winner: SeatSchema })),
    tricksWon: perSeat(z.number().int().min(0).max(13)),
    /** §8 — the layout, one row per suit (♣ ♦ ♥ ♠), null until its Jack is played. */
    rows: perSeat(RowSchema.nullable()),
    layoutPlays: z.array(TrickPlaySchema),
    /** §8.3 — the players who are out, first out first. */
    finished: z.array(SeatSchema),
  }),
});
export type TrixMatchView = z.infer<typeof TrixMatchViewSchema>;

/**
 * `match:event` → `event` in a Trix match, sent to every seat. Strict for the same reason as the
 * view. `DECK_REVEALED` comes only once its deal is over.
 */
export const TrixEventSchema = z.discriminatedUnion('type', [
  z.strictObject({
    type: z.literal('ROUND_STARTED'),
    roundNumber: z.number().int(),
    dealer: SeatSchema,
    king: SeatSchema,
    commitment: Hex32Schema,
  }),
  z.strictObject({ type: z.literal('TURN'), seat: SeatSchema }),
  z.strictObject({
    type: z.literal('CONTRACT_CHOSEN'),
    seat: SeatSchema,
    contract: TrixContractSchema,
  }),
  z.strictObject({ type: z.literal('DOUBLED'), seat: SeatSchema, cards: z.array(CardIdSchema) }),
  z.strictObject({ type: z.literal('PHASE_CHANGED'), phase: TrixPhaseSchema }),
  z.strictObject({ type: z.literal('CARD_PLAYED'), seat: SeatSchema, card: CardIdSchema }),
  z.strictObject({
    type: z.literal('TRICK_WON'),
    seat: SeatSchema,
    trick: z.number().int().min(1).max(13),
    plays: z.array(TrickPlaySchema),
  }),
  z.strictObject({ type: z.literal('PASSED'), seat: SeatSchema }),
  z.strictObject({
    type: z.literal('PLAYER_OUT'),
    seat: SeatSchema,
    place: z.number().int().min(1).max(4),
  }),
  z.strictObject({ type: z.literal('ROUND_ENDED') }),
  z.strictObject({
    type: z.literal('ROUND_SCORED'),
    roundNumber: z.number().int(),
    scores: perSeat(z.number().int()),
    totals: perSeat(z.number().int()),
  }),
  z.strictObject({
    type: z.literal('DECK_REVEALED'),
    roundNumber: z.number().int(),
    ...DealRevealSchema.shape,
  }),
  z.strictObject({ type: z.literal('MATCH_ENDED'), ranking: RankingSchema }),
  /** The server's own: a bot made the next move for a player who is away or out of time. */
  z.strictObject({
    type: z.literal('AUTO_PLAYED'),
    seat: SeatSchema,
    reason: z.enum(['TIMEOUT', 'AWAY']),
  }),
]);
export type TrixEvent = z.infer<typeof TrixEventSchema>;
