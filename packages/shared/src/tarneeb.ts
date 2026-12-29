import { z } from 'zod';

import { CardIdSchema, Hex32Schema } from './deck';
import { SeatSchema } from './rooms';

/**
 * Tarneeb on the wire (LAM-74): the moves, seat view and events of the engine's `tarneebGame`, which
 * is their source of truth. Rules: docs/TARNEEB_RULES.md.
 */

/** TARNEEB_RULES §1 — one value per team: seats 0 and 2 first, then seats 1 and 3. */
export function perTeam<T extends z.ZodType>(value: T) {
  return z.tuple([value, value]);
}

const perSeat = <T extends z.ZodType>(value: T) => z.tuple([value, value, value, value]);

/** TARNEEB_RULES §4 — the suits a bid can name, low to high; there is no Sans. */
export const TarneebTrumpSchema = z.enum(['clubs', 'diamonds', 'hearts', 'spades']);
export type TarneebTrump = z.infer<typeof TarneebTrumpSchema>;

/** TARNEEB_RULES §3.1 — a number of tricks and the trump suit. */
export const TarneebBidSchema = z.object({
  tricks: z.number().int().min(1).max(13),
  trump: TarneebTrumpSchema,
});
export type TarneebBid = z.infer<typeof TarneebBidSchema>;

/** TARNEEB_RULES §3–§5 — a move, mirrored from the engine's `TarneebAction`. */
export const TarneebActionSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('PASS') }),
  TarneebBidSchema.extend({ type: z.literal('BID') }),
  z.object({ type: z.literal('PLAY_CARD'), card: CardIdSchema }),
]);
export type TarneebAction = z.infer<typeof TarneebActionSchema>;

const TarneebPhaseSchema = z.enum(['BIDDING', 'PLAYING', 'REDEAL', 'ENDED']);
const TrickPlaySchema = z.object({ seat: SeatSchema, card: CardIdSchema });
const RankingSchema = z.array(
  z.object({ seat: SeatSchema, total: z.number().int(), place: z.number().int().min(1).max(4) }),
);

/** The match's rules as the engine keeps them (`TarneebRuleConfig`). */
const TarneebConfigSchema = z.object({
  minBid: z.number().int(),
  allPass: z.literal('redeal'),
  sansAllowed: z.literal(false),
  firstLead: z.literal('anyCard'),
  turnTimeoutMs: z.number().int(),
  scoring: z.object({ kabootMade: z.number().int(), kabootMissed: z.number().int() }),
  targetScore: z.number().int(),
});

/** §2 — the deck and salt of a finished deal. */
const DealRevealSchema = z.object({
  deckOrder: z.array(CardIdSchema).length(52),
  salt: Hex32Schema,
  commitment: Hex32Schema,
});

/**
 * `match:view` → `view`: a Tarneeb match as one seat may see it. The only hand in it is
 * `round.hand`, the viewer's own.
 *
 * Threat: a field that would carry a partner's hand or the live deck. Both objects are strict, so a
 * field nobody described here fails the tests that parse every view a socket receives.
 */
export const TarneebMatchViewSchema = z.strictObject({
  config: TarneebConfigSchema,
  status: z.enum(['IN_ROUND', 'BETWEEN_ROUNDS', 'ENDED']),
  roundNumber: z.number().int().min(1),
  dealer: SeatSchema,
  commitment: Hex32Schema,
  totals: perTeam(z.number().int()),
  /** Every scored round, with the reveal of its deal. */
  history: z.array(
    z.object({
      roundNumber: z.number().int().min(1),
      dealer: SeatSchema,
      result: z.object({
        buyer: SeatSchema,
        contract: TarneebBidSchema,
        teamTricks: perTeam(z.number().int()),
      }),
      scores: perTeam(z.number().int()),
      reveal: DealRevealSchema,
    }),
  ),
  /** §7 — one row per seat, the winning team first; null until the match has ended. */
  ranking: RankingSchema.nullable(),
  round: z.strictObject({
    seat: SeatSchema,
    hand: z.array(CardIdSchema).max(13),
    config: TarneebConfigSchema,
    dealer: SeatSchema,
    phase: TarneebPhaseSchema,
    turn: SeatSchema.nullable(),
    seats: perSeat(z.object({ passed: z.boolean(), lastBid: TarneebBidSchema.nullable() })),
    highestBid: TarneebBidSchema.extend({ seat: SeatSchema }).nullable(),
    /** §3.5 — set, with the contract, once the bidding is over. */
    buyer: SeatSchema.nullable(),
    contract: TarneebBidSchema.nullable(),
    handSizes: perSeat(z.number().int().min(0).max(13)),
    currentTrick: z.array(TrickPlaySchema),
    completedTricks: z.array(z.object({ plays: z.array(TrickPlaySchema), winner: SeatSchema })),
    teamTricks: perTeam(z.number().int()),
  }),
});
export type TarneebMatchView = z.infer<typeof TarneebMatchViewSchema>;

/**
 * `match:event` → `event` in a Tarneeb match, sent to every seat. Strict for the same reason as the
 * view: nothing hidden can be added to an event unnoticed. `DECK_REVEALED` comes only once its deal
 * is over.
 */
export const TarneebEventSchema = z.discriminatedUnion('type', [
  z.strictObject({
    type: z.literal('ROUND_STARTED'),
    roundNumber: z.number().int(),
    dealer: SeatSchema,
    commitment: Hex32Schema,
  }),
  z.strictObject({ type: z.literal('TURN'), seat: SeatSchema }),
  z.strictObject({ type: z.literal('PASSED'), seat: SeatSchema }),
  z.strictObject({ type: z.literal('BID_MADE'), seat: SeatSchema, ...TarneebBidSchema.shape }),
  z.strictObject({ type: z.literal('BUYER_DECIDED'), seat: SeatSchema, ...TarneebBidSchema.shape }),
  z.strictObject({ type: z.literal('PHASE_CHANGED'), phase: TarneebPhaseSchema }),
  z.strictObject({ type: z.literal('REDEAL'), nextDealer: SeatSchema }),
  z.strictObject({ type: z.literal('CARD_PLAYED'), seat: SeatSchema, card: CardIdSchema }),
  z.strictObject({
    type: z.literal('TRICK_WON'),
    seat: SeatSchema,
    team: z.union([z.literal(0), z.literal(1)]),
    trick: z.number().int().min(1).max(13),
    plays: z.array(TrickPlaySchema),
  }),
  z.strictObject({ type: z.literal('ROUND_ENDED'), teamTricks: perTeam(z.number().int()) }),
  z.strictObject({
    type: z.literal('ROUND_SCORED'),
    roundNumber: z.number().int(),
    scores: perTeam(z.number().int()),
    totals: perTeam(z.number().int()),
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
export type TarneebEvent = z.infer<typeof TarneebEventSchema>;
