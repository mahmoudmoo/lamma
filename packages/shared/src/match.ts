import { z } from 'zod';

import { CardIdSchema } from './deck';
import { SeatSchema } from './rooms';
import { TarneebActionSchema, TarneebMatchViewSchema } from './tarneeb';
import { TrixActionSchema, TrixMatchViewSchema } from './trix';

import type { GameType } from './games';

/** Socket.IO namespace of a live match (LAM-59). */
export const MATCH_NAMESPACE = '/match';

/** GAME_RULES §8 — a bot's move takes 0.6–1.2 s so the humans at the table can follow it. */
export const BOT_DELAY_MIN_MS = 600;
export const BOT_DELAY_MAX_MS = 1200;

/** How long the result of a round stays on screen before the next deal. */
export const BETWEEN_ROUNDS_MS = 4000;

/** GAME_RULES §1 — the trumps a call can name, mirrored from the engine's `TRUMPS`. */
export const TrumpSchema = z.enum(['clubs', 'diamonds', 'hearts', 'spades', 'sans']);
export type Trump = z.infer<typeof TrumpSchema>;

/** GAME_RULES §3–§5 — a move of Estimation, mirrored from the engine's `RoundAction`. */
export const EstimationActionSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('PASS') }),
  z.object({
    type: z.literal('CALL'),
    tricks: z.number().int().min(0).max(13),
    trump: TrumpSchema,
  }),
  z.object({ type: z.literal('DASH_CALL') }),
  /** GAME_RULES §3.3 — "no" to the Dash Call question that opens a round. */
  z.object({ type: z.literal('NO_DASH_CALL') }),
  z.object({ type: z.literal('ESTIMATE'), tricks: z.number().int().min(0).max(13) }),
  z.object({ type: z.literal('PLAY_CARD'), card: CardIdSchema }),
]);
export type EstimationAction = z.infer<typeof EstimationActionSchema>;

/** Per game: a {@link GameType} without a move schema does not compile. */
const ACTION_SCHEMAS = {
  ESTIMATION: EstimationActionSchema,
  TARNEEB: TarneebActionSchema,
  TRIX: TrixActionSchema,
} as const satisfies Record<GameType, z.ZodType<{ type: string }>>;

/** A move of any game. */
export type MatchAction = z.infer<(typeof ACTION_SCHEMAS)[GameType]>;

/** What validates the moves of a match that plays `gameType`: another game's moves are refused. */
export function actionSchemaFor(gameType: GameType): z.ZodType<MatchAction> {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return ACTION_SCHEMAS[gameType];
}

/** Client → server match events. */
export const MatchClientEvent = {
  /** `{ matchId }`, answered by a {@link MatchAck}; then `match:view` follows. Also the reconnect. */
  JOIN: 'match:join',
  /** `{ matchId, action, clientSeq }`. Only a refusal is answered, with `match:error`. */
  ACTION: 'match:action',
} as const;

/** Server → client match events. */
export const MatchServerEvent = {
  /** {@link MatchViewPayload}, to one seat only: its own hand and the public state. */
  VIEW: 'match:view',
  /** {@link MatchEventPayload}, to every seat: what happened (no hands; the deal after the reveal). */
  EVENT: 'match:event',
  /** {@link MatchErrorPayload}, to the socket whose move was refused. */
  ERROR: 'match:error',
} as const;

export const MatchJoinPayloadSchema = z.object({ matchId: z.uuid() });

export const MatchActionPayloadSchema = z.object({
  matchId: z.uuid(),
  /**
   * A {@link MatchAction}. The match knows its game, so the server checks the rest of the move with
   * {@link actionSchemaFor} once it has found the match.
   */
  action: z.looseObject({ type: z.string() }),
  /** The client's own counter, echoed in `match:error` so it can tell which move was refused. */
  clientSeq: z.number().int().min(0),
});
export type MatchActionPayload = z.infer<typeof MatchActionPayloadSchema>;

/** Game intents a player may send: 5 per second (Standards §10), counted per player. */
export const MATCH_ACTION_RATE_LIMIT = 5;
export const MATCH_ACTION_RATE_WINDOW_MS = 1000;

/** Codes of `match:error` and of a refused `match:join`. */
export const MatchErrorCode = {
  /** The match is not live here (finished, or never started). */
  MATCH_NOT_FOUND: 'MATCH_NOT_FOUND',
  /** The player has no seat at this match. */
  NOT_IN_MATCH: 'NOT_IN_MATCH',
  /** Refused join: this app has no table for the match's game (`auth.games`); update it. */
  APP_UPDATE_REQUIRED: 'APP_UPDATE_REQUIRED',
  /** The rules refused the move; `reason` says why (`NOT_YOUR_TURN`, `MUST_FOLLOW_SUIT`, …). */
  ILLEGAL_ACTION: 'ILLEGAL_ACTION',
  VALIDATION_ERROR: 'VALIDATION_ERROR',
  UNAUTHORIZED: 'UNAUTHORIZED',
  /** More than {@link MATCH_ACTION_RATE_LIMIT} moves within a second; the move was dropped. */
  RATE_LIMITED: 'RATE_LIMITED',
  INTERNAL_ERROR: 'INTERNAL_ERROR',
} as const;
export type MatchErrorCode = (typeof MatchErrorCode)[keyof typeof MatchErrorCode];

export const MatchErrorPayloadSchema = z.object({
  /** Null when the payload was too broken to read a `clientSeq` from. */
  clientSeq: z.number().int().nullable(),
  code: z.string(),
  /** The engine's reason for an `ILLEGAL_ACTION`. */
  reason: z.string().optional(),
  message: z.string(),
});
export type MatchErrorPayload = z.infer<typeof MatchErrorPayloadSchema>;

export const MatchAckSchema = z.discriminatedUnion('ok', [
  z.object({ ok: z.literal(true), seat: SeatSchema }),
  z.object({ ok: z.literal(false), error: z.object({ code: z.string(), message: z.string() }) }),
]);
export type MatchAck = z.infer<typeof MatchAckSchema>;

const MatchViewBaseSchema = z.object({
  matchId: z.uuid(),
  seat: SeatSchema,
  version: z.number().int().min(0),
  deadline: z.iso.datetime().nullable(),
});

const EstimationViewPayloadSchema = MatchViewBaseSchema.extend({
  gameType: z.literal('ESTIMATION'),
  legal: z.array(EstimationActionSchema),
  view: z.looseObject({
    status: z.enum(['IN_ROUND', 'BETWEEN_ROUNDS', 'ENDED']),
    roundNumber: z.number().int(),
    commitment: z.string(),
    round: z.looseObject({
      seat: SeatSchema,
      turn: SeatSchema.nullable(),
      hand: z.array(CardIdSchema),
    }),
  }),
});

const TarneebViewPayloadSchema = MatchViewBaseSchema.extend({
  gameType: z.literal('TARNEEB'),
  legal: z.array(TarneebActionSchema),
  view: TarneebMatchViewSchema,
});

const TrixViewPayloadSchema = MatchViewBaseSchema.extend({
  gameType: z.literal('TRIX'),
  legal: z.array(TrixActionSchema),
  view: TrixMatchViewSchema,
});

/**
 * `match:view` — the match as one seat may see it (the engine's `viewFor`): its own hand under
 * `view.round.hand`, everything else public. `gameType` tells what `legal` and `view` hold.
 * `version` grows with every move, so a client drops a view older than the one it shows. `deadline`
 * is when the seat to move runs out of time.
 */
export const MatchViewPayloadSchema = z.discriminatedUnion('gameType', [
  EstimationViewPayloadSchema,
  TarneebViewPayloadSchema,
  TrixViewPayloadSchema,
]);
export type MatchViewPayload = z.infer<typeof MatchViewPayloadSchema>;

/**
 * `match:event` — one public event of the engine (`ROUND_STARTED`, `CARD_PLAYED`, `TRICK_WON`,
 * `DECK_REVEALED` with `deckOrder` and `salt`, `MATCH_ENDED`, …), plus who played it by timeout.
 * Tarneeb's are described by `TarneebEventSchema`, Trix's by `TrixEventSchema`.
 */
export const MatchEventPayloadSchema = z.object({
  matchId: z.uuid(),
  version: z.number().int().min(0),
  event: z.looseObject({ type: z.string() }),
});
export type MatchEventPayload = z.infer<typeof MatchEventPayloadSchema>;
