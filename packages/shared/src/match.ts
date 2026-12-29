import { z } from 'zod';

import { GameTypeSchema } from './games';
import { SeatSchema } from './rooms';

/** Socket.IO namespace of a live match (LAM-59). */
export const MATCH_NAMESPACE = '/match';

/** GAME_RULES §8 — a bot's move takes 0.6–1.2 s so the humans at the table can follow it. */
export const BOT_DELAY_MIN_MS = 600;
export const BOT_DELAY_MAX_MS = 1200;

/** How long the result of a round stays on screen before the next deal. */
export const BETWEEN_ROUNDS_MS = 4000;

/** A card id 0–51 (see `DECK_FORMAT`). */
export const CardIdSchema = z.number().int().min(0).max(51);

/** GAME_RULES §1 — the trumps a call can name, mirrored from the engine's `TRUMPS`. */
export const TrumpSchema = z.enum(['clubs', 'diamonds', 'hearts', 'spades', 'sans']);
export type Trump = z.infer<typeof TrumpSchema>;

/** GAME_RULES §3–§5 — a move, mirrored from the engine's `RoundAction`. */
export const MatchActionSchema = z.discriminatedUnion('type', [
  z.object({ type: z.literal('PASS') }),
  z.object({
    type: z.literal('CALL'),
    tricks: z.number().int().min(0).max(13),
    trump: TrumpSchema,
  }),
  z.object({ type: z.literal('DASH_CALL') }),
  z.object({ type: z.literal('ESTIMATE'), tricks: z.number().int().min(0).max(13) }),
  z.object({ type: z.literal('PLAY_CARD'), card: CardIdSchema }),
]);
export type MatchAction = z.infer<typeof MatchActionSchema>;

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
  action: MatchActionSchema,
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

/**
 * `match:view` — the match as one seat may see it (the engine's `MatchView`): its own hand under
 * `view.round.hand`, everything else public. `version` grows with every move, so a client drops
 * a view older than the one it shows. `deadline` is when the seat to move runs out of time.
 */
export const MatchViewPayloadSchema = z.object({
  matchId: z.uuid(),
  /** Tells what `legal` and `view` hold. */
  gameType: GameTypeSchema,
  seat: SeatSchema,
  version: z.number().int().min(0),
  deadline: z.iso.datetime().nullable(),
  legal: z.array(MatchActionSchema),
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
export type MatchViewPayload = z.infer<typeof MatchViewPayloadSchema>;

/**
 * `match:event` — one public event of the engine (`ROUND_STARTED`, `CARD_PLAYED`, `TRICK_WON`,
 * `DECK_REVEALED` with `deckOrder` and `salt`, `MATCH_ENDED`, …), plus who played it by timeout.
 */
export const MatchEventPayloadSchema = z.object({
  matchId: z.uuid(),
  version: z.number().int().min(0),
  event: z.looseObject({ type: z.string() }),
});
export type MatchEventPayload = z.infer<typeof MatchEventPayloadSchema>;
