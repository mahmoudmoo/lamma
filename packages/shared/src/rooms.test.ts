import * as rooms from './rooms';
import { DEFAULT_ROOM_RULES, DEFAULT_TARNEEB_RULES } from './rules';

const {
  BotLevelSchema,
  CreateRoomResultSchema,
  JoinRoomBodySchema,
  LOBBY_ACTION_RATE_LIMIT,
  LOBBY_ACTION_RATE_WINDOW_MS,
  LobbySeatSchema,
  LobbyStateSchema,
  MAX_INVITES_PER_EVENT,
  MatchStartingPayloadSchema,
  ROOMS_NAMESPACE,
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  RoomAckSchema,
  RoomAddBotPayloadSchema,
  REMATCH_SECONDS,
  RoomClientEvent,
  RoomCodeSchema,
  RoomEmptyPayloadSchema,
  RoomEventPayloadSchema,
  RoomIdParamSchema,
  RoomInvitePayloadSchema,
  RoomInviteRespondPayloadSchema,
  RoomInviteSchema,
  RoomJoinPayloadSchema,
  RoomKickPayloadSchema,
  RoomReadyPayloadSchema,
  RoomRemoveBotPayloadSchema,
  RoomServerEvent,
  RoomSitPayloadSchema,
  RoomStatusSchema,
  SEAT_COUNT,
  SeatSchema,
  SeatedBotLevelSchema,
} = rooms;

const ID = '7d1b2c64-34a8-4c5e-9a2f-3f2a9b8c1d10';
const USER = { id: ID, username: 'nour', displayName: 'Nour', avatarUrl: null };
const STATE = {
  id: ID,
  code: 'ABCDEF',
  status: 'LOBBY',
  hostId: ID,
  gameType: 'ESTIMATION',
  seats: [
    { seat: 0, kind: 'HUMAN', user: USER, ready: true },
    { seat: 1, kind: 'BOT', level: 'HARD' },
    { seat: 2, kind: 'EMPTY' },
    { seat: 3, kind: 'EMPTY' },
  ],
  rules: DEFAULT_ROOM_RULES,
  rematchUntil: null,
};

describe('room constants', () => {
  it('has four seats, six-character codes without look-alikes and a /rooms namespace', () => {
    expect(SEAT_COUNT).toBe(4);
    expect(ROOM_CODE_LENGTH).toBe(6);
    expect(ROOM_CODE_ALPHABET).not.toMatch(/[01IOL]/);
    expect(ROOMS_NAMESPACE).toBe('/rooms');
    expect(MAX_INVITES_PER_EVENT).toBe(10);
    expect(REMATCH_SECONDS).toBe(30);
  });

  it('allows 20 lobby events per player in 10 s (LAM-67)', () => {
    expect([LOBBY_ACTION_RATE_LIMIT, LOBBY_ACTION_RATE_WINDOW_MS]).toEqual([20, 10_000]);
  });

  it('names every event in the documented contract', () => {
    expect(Object.values(RoomClientEvent)).toEqual([
      'room:join',
      'room:invite',
      'room:invite:respond',
      'room:sit',
      'room:addBot',
      'room:removeBot',
      'room:kick',
      'room:ready',
      'room:leave',
      'room:start',
      'room:rematch',
      'room:setRules',
    ]);
    expect(Object.values(RoomServerEvent)).toEqual([
      'room:state',
      'invite:received',
      'room:kicked',
      'room:closed',
      'room:replaced',
      'match:starting',
    ]);
  });
});

describe('RoomCodeSchema', () => {
  it('trims and upper-cases a typed code', () => {
    expect(RoomCodeSchema.parse(' abc234 ')).toBe('ABC234');
    expect(JoinRoomBodySchema.parse({ code: 'xyzk9m' })).toEqual({ code: 'XYZK9M' });
  });

  it.each(['ABCDE', 'ABCDEFG', 'AB-DEF', ''])('rejects %j', (code) => {
    expect(RoomCodeSchema.safeParse(code).success).toBe(false);
  });
});

describe('lobby state', () => {
  it('accepts a full lobby view', () => {
    expect(LobbyStateSchema.parse(STATE)).toEqual(STATE);
    expect(RoomStatusSchema.options).toEqual(['LOBBY', 'PLAYING', 'CLOSED']);
  });

  it('holds the rules of its own game (LAM-74)', () => {
    const tarneeb = { ...STATE, gameType: 'TARNEEB', rules: DEFAULT_TARNEEB_RULES };
    expect(LobbyStateSchema.parse(tarneeb)).toEqual(tarneeb);
    expect(LobbyStateSchema.safeParse({ ...STATE, gameType: 'TARNEEB' }).success).toBe(false);
    expect(LobbyStateSchema.safeParse({ ...tarneeb, gameType: 'ESTIMATION' }).success).toBe(false);
  });

  it('needs exactly four seats numbered 0-3', () => {
    expect(LobbyStateSchema.safeParse({ ...STATE, seats: STATE.seats.slice(1) }).success).toBe(
      false,
    );
    expect(SeatSchema.safeParse(4).success).toBe(false);
    expect(LobbySeatSchema.safeParse({ seat: 0, kind: 'GHOST' }).success).toBe(false);
  });

  it('seats EASY or NORMAL bots, and can show HARD ones', () => {
    expect(BotLevelSchema.options).toEqual(['EASY', 'NORMAL']);
    expect(SeatedBotLevelSchema.options).toEqual(['EASY', 'NORMAL', 'HARD']);
  });
});

describe('REST bodies', () => {
  it('parses the create result, room id params and invites', () => {
    expect(CreateRoomResultSchema.parse({ id: ID, code: 'ABCDEF' })).toEqual({
      id: ID,
      code: 'ABCDEF',
    });
    expect(RoomIdParamSchema.safeParse({ id: 'nope' }).success).toBe(false);
    const invite = {
      roomId: ID,
      gameType: 'ESTIMATION',
      from: USER,
      createdAt: '2026-12-18T16:00:00.000Z',
    };
    expect(RoomInviteSchema.parse(invite)).toEqual(invite);
  });
});

describe('socket payloads', () => {
  it('validates each client event', () => {
    expect(RoomJoinPayloadSchema.safeParse({ roomId: ID }).success).toBe(true);
    expect(RoomInvitePayloadSchema.safeParse({ userIds: [] }).success).toBe(false);
    expect(RoomInvitePayloadSchema.safeParse({ userIds: Array<string>(11).fill(ID) }).success).toBe(
      false,
    );
    expect(RoomInviteRespondPayloadSchema.parse({ roomId: ID, accept: true })).toEqual({
      roomId: ID,
      accept: true,
    });
    expect(RoomSitPayloadSchema.safeParse({ seat: -1 }).success).toBe(false);
    expect(RoomAddBotPayloadSchema.parse({ seat: 2 })).toEqual({ seat: 2, level: 'NORMAL' });
    expect(RoomAddBotPayloadSchema.safeParse({ seat: 2, level: 'HARD' }).success).toBe(false);
    expect(RoomRemoveBotPayloadSchema.parse({ seat: 3 })).toEqual({ seat: 3 });
    expect(RoomKickPayloadSchema.safeParse({ userId: 'x' }).success).toBe(false);
    expect(RoomReadyPayloadSchema.parse({ ready: false })).toEqual({ ready: false });
    expect(RoomEmptyPayloadSchema.safeParse(undefined).success).toBe(true);
  });

  it('validates server payloads and acks', () => {
    expect(RoomEventPayloadSchema.parse({ roomId: ID })).toEqual({ roomId: ID });
    expect(MatchStartingPayloadSchema.parse({ roomId: ID, matchId: ID })).toEqual({
      roomId: ID,
      matchId: ID,
    });
    expect(RoomAckSchema.parse({ ok: true })).toEqual({ ok: true });
    expect(RoomAckSchema.parse({ ok: true, state: STATE })).toEqual({ ok: true, state: STATE });
    expect(
      RoomAckSchema.parse({ ok: false, error: { code: 'ROOM_FULL', message: 'Full' } }),
    ).toEqual({ ok: false, error: { code: 'ROOM_FULL', message: 'Full' } });
    expect(RoomAckSchema.safeParse({ ok: false }).success).toBe(false);
  });
});
