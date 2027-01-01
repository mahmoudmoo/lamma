import { z } from 'zod';

import { CardIdSchema } from './deck';
import { PublicUserSchema } from './friends';
import { GameTypeSchema } from './games';
import { TrumpSchema } from './match';
import { SeatedBotLevelSchema, SeatSchema } from './rooms';
import { RoomRulesSchema, TarneebRulesSchema, TrixRulesSchema } from './rules';
import { perTeam, TarneebBidSchema } from './tarneeb';
import { TrixContractSchema, TrixDoubleSchema } from './trix';

/** Matches per `GET /matches` page unless `limit` says otherwise, and the most it may ask for. */
export const MATCH_HISTORY_PAGE_SIZE = 20;
export const MATCH_HISTORY_MAX_PAGE_SIZE = 50;

/** `GET /matches?mine=1&cursor=…&limit=…`: the caller's finished matches, newest first. */
export const MatchHistoryQuerySchema = z.object({
  /** Only the caller's own matches can be listed; `mine=1` says so explicitly. */
  mine: z.literal('1').optional(),
  /** `nextCursor` of the previous page. */
  cursor: z.string().min(1).max(200).optional(),
  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(MATCH_HISTORY_MAX_PAGE_SIZE)
    .default(MATCH_HISTORY_PAGE_SIZE),
});
export type MatchHistoryQuery = z.infer<typeof MatchHistoryQuerySchema>;

export const MatchIdParamSchema = z.object({ id: z.uuid() });

/**
 * Who sat in a seat when the match was dealt: a player (`user`), a bot (`botLevel`), or neither
 * once that player's account was deleted.
 */
export const MatchSeatSchema = z.object({
  seat: SeatSchema,
  user: PublicUserSchema.nullable(),
  botLevel: SeatedBotLevelSchema.nullable(),
});
export type MatchSeat = z.infer<typeof MatchSeatSchema>;

/**
 * GAME_RULES §7: a seat's final total and place; tied totals share a place (1, 1, 3, 4).
 * TARNEEB_RULES §7: partners share their team's total and place (1, 1, 3, 3).
 */
export const StandingSchema = z.object({
  seat: SeatSchema,
  total: z.number().int(),
  place: z.number().int().min(1).max(4),
});
export type Standing = z.infer<typeof StandingSchema>;

/** One row of the match history list. */
export const MatchSummarySchema = z.object({
  id: z.uuid(),
  gameType: GameTypeSchema,
  startedAt: z.iso.datetime(),
  endedAt: z.iso.datetime(),
  players: z.array(MatchSeatSchema).length(4),
  /** Best place first; ties in seat order. */
  standings: z.array(StandingSchema).length(4),
  mySeat: SeatSchema,
  myPlace: z.number().int().min(1).max(4),
});
export type MatchSummary = z.infer<typeof MatchSummarySchema>;

export const MatchHistoryPageSchema = z.object({
  items: z.array(MatchSummarySchema),
  /** Pass as `cursor` for the next page; null on the last page. */
  nextCursor: z.string().nullable(),
});
export type MatchHistoryPage = z.infer<typeof MatchHistoryPageSchema>;

/**
 * The deal of a round as stored, in any game. Until the round is revealed `deckOrder` and `salt`
 * are null. Once revealed, anyone can check the deal: sha256 of the deck order and salt must equal
 * `commitment` (Standards §10).
 */
const RoundDealSchema = z.object({
  number: z.number().int().min(1),
  dealer: SeatSchema,
  commitment: z.string(),
  deckOrder: z.array(CardIdSchema).length(52).nullable(),
  salt: z.string().nullable(),
});

/** One round of an Estimation match; what the players did in it is null until it is scored. */
export const RoundResultSchema = RoundDealSchema.extend({
  /** The caller and their contract; both null when every seat passed (GAME_RULES §3.6). */
  call: z
    .object({
      caller: SeatSchema.nullable(),
      contract: z.object({ tricks: z.number().int(), trump: TrumpSchema }).nullable(),
    })
    .nullable(),
  /** Per seat; null for a seat that never estimated. */
  estimates: z.array(z.number().int().nullable()).length(4).nullable(),
  tricks: z.array(z.number().int()).length(4).nullable(),
  scores: z.array(z.number().int()).length(4).nullable(),
});
export type RoundResult = z.infer<typeof RoundResultSchema>;

/**
 * One round of a Tarneeb match (LAM-74); what the players did in it is null until it is scored.
 * Tricks and scores are per team: team 0 is seats 0 and 2, team 1 is seats 1 and 3
 * (TARNEEB_RULES §1).
 */
export const TarneebRoundResultSchema = RoundDealSchema.extend({
  /** §3.5, §4.1 — the highest bidder and their bid, whose suit was the trump. */
  call: z.object({ buyer: SeatSchema, contract: TarneebBidSchema }).nullable(),
  tricks: perTeam(z.number().int()).nullable(),
  scores: perTeam(z.number().int()).nullable(),
});
export type TarneebRoundResult = z.infer<typeof TarneebRoundResultSchema>;

/**
 * One round of a Trix match (LAM-95); what the players did in it is null until it is scored. Tricks
 * and scores are per seat.
 */
export const TrixRoundResultSchema = RoundDealSchema.extend({
  /** §3, §6, §8 — whose kingdom, which game, what was doubled, and Trix's finishing order. */
  call: z
    .object({
      king: SeatSchema,
      contract: TrixContractSchema,
      doubles: z.array(TrixDoubleSchema),
      finished: z.array(SeatSchema),
    })
    .nullable(),
  tricks: z.array(z.number().int()).length(4).nullable(),
  scores: z.array(z.number().int()).length(4).nullable(),
});
export type TrixRoundResult = z.infer<typeof TrixRoundResultSchema>;

/** What the details of a match show whatever its game is. */
const MatchDetailBaseSchema = z.object({
  id: z.uuid(),
  /** The room it was played in: its lobby is where the players go back for a rematch. */
  roomId: z.uuid(),
  startedAt: z.iso.datetime(),
  /** Null while the match is still being played. */
  endedAt: z.iso.datetime().nullable(),
  players: z.array(MatchSeatSchema).length(4),
  /** Null until the match is finished, and for a match abandoned before its end. */
  standings: z.array(StandingSchema).length(4).nullable(),
  mySeat: SeatSchema,
});

/**
 * `GET /matches/:id`, for the match's players only. `gameType` tells what `rounds` and `rules`
 * hold; `rules` are the house rules it was played by (LAM-68), null when they can't be read.
 */
export const MatchDetailSchema = z.discriminatedUnion('gameType', [
  MatchDetailBaseSchema.extend({
    gameType: z.literal('ESTIMATION'),
    rounds: z.array(RoundResultSchema),
    rules: RoomRulesSchema.nullable(),
  }),
  MatchDetailBaseSchema.extend({
    gameType: z.literal('TARNEEB'),
    rounds: z.array(TarneebRoundResultSchema),
    rules: TarneebRulesSchema.nullable(),
  }),
  MatchDetailBaseSchema.extend({
    gameType: z.literal('TRIX'),
    rounds: z.array(TrixRoundResultSchema),
    rules: TrixRulesSchema.nullable(),
  }),
]);
export type MatchDetail = z.infer<typeof MatchDetailSchema>;
