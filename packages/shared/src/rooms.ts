import { z } from 'zod';

import { PublicUserSchema } from './friends';

/** Seats at a Lamma table (GAME_RULES §1). */
export const SEAT_COUNT = 4;

/**
 * Letters and digits of a room code. No 0/O, 1/I/L: the code is read aloud and typed from a
 * screenshot, so look-alike characters would cause failed joins.
 */
export const ROOM_CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const ROOM_CODE_LENGTH = 6;

/** Seconds the players get to press Ready again after the host asks for a rematch (LAM-62). */
export const REMATCH_SECONDS = 30;

/** Most players one `room:invite` may name. */
export const MAX_INVITES_PER_EVENT = 10;

/** A room code as typed: trimmed and upper-cased before it is checked. */
export const RoomCodeSchema = z
  .string()
  .trim()
  .toUpperCase()
  .length(ROOM_CODE_LENGTH)
  .regex(/^[A-Z0-9]+$/, 'Letters and digits only');

/**
 * The ⚙️ house rules a room plays with. Every room uses the confirmed defaults until the host can
 * edit them (LAM-68).
 */
export const RoomRulesSchema = z.object({
  rounds: z.number().int(),
  minCall: z.number().int(),
  dashCall: z.boolean(),
  maxDashCallsPerRound: z.number().int(),
  turnSeconds: z.number().int(),
});
export type RoomRules = z.infer<typeof RoomRulesSchema>;

/** GAME_RULES defaults confirmed in LAM-53. */
export const DEFAULT_ROOM_RULES: RoomRules = Object.freeze({
  rounds: 18,
  minCall: 4,
  dashCall: true,
  maxDashCallsPerRound: 2,
  turnSeconds: 30,
});

export const RoomStatusSchema = z.enum(['LOBBY', 'PLAYING', 'CLOSED']);
export type RoomStatus = z.infer<typeof RoomStatusSchema>;

/** Bot strengths a host may seat (engine `BotDifficulty`). */
export const BotLevelSchema = z.enum(['EASY', 'NORMAL']);
export type BotLevel = z.infer<typeof BotLevelSchema>;

/** Bot strengths a lobby can show: the seatable ones plus HARD, which the database already knows. */
export const SeatedBotLevelSchema = z.enum(['EASY', 'NORMAL', 'HARD']);
export type SeatedBotLevel = z.infer<typeof SeatedBotLevelSchema>;

export const SeatSchema = z
  .number()
  .int()
  .min(0)
  .max(SEAT_COUNT - 1);

/** One seat of the lobby: empty, a player, or a bot. */
export const LobbySeatSchema = z.discriminatedUnion('kind', [
  z.object({ seat: SeatSchema, kind: z.literal('EMPTY') }),
  z.object({
    seat: SeatSchema,
    kind: z.literal('HUMAN'),
    user: PublicUserSchema,
    ready: z.boolean(),
  }),
  z.object({ seat: SeatSchema, kind: z.literal('BOT'), level: SeatedBotLevelSchema }),
]);
export type LobbySeat = z.infer<typeof LobbySeatSchema>;

/**
 * What every member of a room sees (`GET /rooms/:id`, `room:state`). The lobby holds no hidden
 * information, so all members get the same view.
 */
export const LobbyStateSchema = z.object({
  id: z.uuid(),
  code: z.string(),
  status: RoomStatusSchema,
  hostId: z.uuid(),
  seats: z.array(LobbySeatSchema).length(SEAT_COUNT),
  rules: RoomRulesSchema,
  /**
   * While the host's rematch waits on the players (LAM-62): players still not ready at this time
   * give their seat to a bot, and the match starts. Null otherwise.
   */
  rematchUntil: z.iso.datetime().nullable(),
});
export type LobbyState = z.infer<typeof LobbyStateSchema>;

/** `POST /rooms` answer. */
export const CreateRoomResultSchema = z.object({ id: z.uuid(), code: z.string() });
export type CreateRoomResult = z.infer<typeof CreateRoomResultSchema>;

/** `POST /rooms/join` body. */
export const JoinRoomBodySchema = z.object({ code: RoomCodeSchema });
export type JoinRoomBody = z.infer<typeof JoinRoomBodySchema>;

export const RoomIdParamSchema = z.object({ id: z.uuid() });

/** A pending invitation (`GET /invites`, `invite:received`). */
export const RoomInviteSchema = z.object({
  roomId: z.uuid(),
  from: PublicUserSchema,
  createdAt: z.iso.datetime(),
});
export type RoomInvite = z.infer<typeof RoomInviteSchema>;

/** Socket.IO namespace of the lobby. */
export const ROOMS_NAMESPACE = '/rooms';

/** Client → server lobby events. Each is answered by a {@link RoomAck}. */
export const RoomClientEvent = {
  JOIN: 'room:join',
  INVITE: 'room:invite',
  INVITE_RESPOND: 'room:invite:respond',
  SIT: 'room:sit',
  ADD_BOT: 'room:addBot',
  REMOVE_BOT: 'room:removeBot',
  KICK: 'room:kick',
  READY: 'room:ready',
  LEAVE: 'room:leave',
  START: 'room:start',
  /** Host, after a finished match: the same table plays again (see {@link REMATCH_SECONDS}). */
  REMATCH: 'room:rematch',
} as const;

/** Server → client lobby events. */
export const RoomServerEvent = {
  /** {@link LobbyState}, to every member after every change. */
  STATE: 'room:state',
  /** {@link RoomInvite}, to the invited player. */
  INVITE_RECEIVED: 'invite:received',
  /** `{ roomId }`, to a player the host removed. */
  KICKED: 'room:kicked',
  /** `{ roomId }`, to the members when the last player left. */
  CLOSED: 'room:closed',
  /** `{ roomId }`, to a player whose seat went to a bot because they missed the rematch. */
  REPLACED: 'room:replaced',
  /** `{ roomId, matchId }`, to the members when the host starts the match. */
  MATCH_STARTING: 'match:starting',
} as const;

export const RoomJoinPayloadSchema = z.object({ roomId: z.uuid() });
export const RoomInvitePayloadSchema = z.object({
  userIds: z.array(z.uuid()).min(1).max(MAX_INVITES_PER_EVENT),
});
export const RoomInviteRespondPayloadSchema = z.object({
  roomId: z.uuid(),
  accept: z.boolean(),
});
export const RoomSitPayloadSchema = z.object({ seat: SeatSchema });
export const RoomAddBotPayloadSchema = z.object({
  seat: SeatSchema,
  level: BotLevelSchema.default('NORMAL'),
});
export const RoomRemoveBotPayloadSchema = z.object({ seat: SeatSchema });
export const RoomKickPayloadSchema = z.object({ userId: z.uuid() });
export const RoomReadyPayloadSchema = z.object({ ready: z.boolean() });
/** `room:leave`, `room:start` and `room:rematch` carry nothing; any payload is ignored. */
export const RoomEmptyPayloadSchema = z.unknown();

export const RoomEventPayloadSchema = z.object({ roomId: z.uuid() });
export const MatchStartingPayloadSchema = z.object({ roomId: z.uuid(), matchId: z.uuid() });

/** Acknowledgement of every client lobby event. */
export const RoomAckSchema = z.discriminatedUnion('ok', [
  z.object({ ok: z.literal(true), state: LobbyStateSchema.optional() }),
  z.object({ ok: z.literal(false), error: z.object({ code: z.string(), message: z.string() }) }),
]);
export type RoomAck = z.infer<typeof RoomAckSchema>;
