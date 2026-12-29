import { DEFAULT_ROOM_RULES, DEFAULT_TARNEEB_RULES, LobbyStateSchema } from '@lamma/shared';

import { RoomStatus } from '../generated/prisma/client';
import { isEmptySeat, toLobbyState } from './lobby-state';

import type { RoomRecord, SeatRecord } from './rooms.repository';

const seat = (overrides: Partial<SeatRecord>): SeatRecord => ({
  seat: 0,
  userId: null,
  isBot: false,
  botLevel: null,
  ready: false,
  user: null,
  ...overrides,
});

describe('lobby state', () => {
  it('tells empty seats from players and bots', () => {
    expect(isEmptySeat(seat({}))).toBe(true);
    expect(isEmptySeat(seat({ userId: 'u' }))).toBe(false);
    expect(isEmptySeat(seat({ isBot: true, botLevel: 'EASY' }))).toBe(false);
  });

  it('shows a player row without a profile as an empty seat rather than leaking a bare id', () => {
    const room: RoomRecord = {
      id: '11111111-1111-4111-8111-111111111111',
      code: 'ABCDEF',
      hostId: '22222222-2222-4222-8222-222222222222',
      status: RoomStatus.LOBBY,
      gameType: 'ESTIMATION',
      ruleConfig: DEFAULT_ROOM_RULES,
      rematchUntil: null,
      seats: [seat({ userId: 'gone' })],
    };

    expect(toLobbyState(room).seats).toEqual([{ seat: 0, kind: 'EMPTY' }]);
    expect(toLobbyState(room)).toMatchObject({ gameType: 'ESTIMATION', rules: DEFAULT_ROOM_RULES });
  });

  it('reads the rules of the room’s own game, and refuses any others', () => {
    const room: RoomRecord = {
      id: '11111111-1111-4111-8111-111111111111',
      code: 'ABCDEF',
      hostId: '22222222-2222-4222-8222-222222222222',
      status: RoomStatus.LOBBY,
      gameType: 'TARNEEB',
      ruleConfig: DEFAULT_TARNEEB_RULES,
      rematchUntil: null,
      seats: [0, 1, 2, 3].map((n) => seat({ seat: n })),
    };

    const lobby = toLobbyState(room);
    expect(LobbyStateSchema.parse(lobby)).toEqual(lobby);
    expect(lobby).toMatchObject({ gameType: 'TARNEEB', rules: DEFAULT_TARNEEB_RULES });
    expect(() => toLobbyState({ ...room, ruleConfig: DEFAULT_ROOM_RULES })).toThrow();
    expect(() =>
      toLobbyState({ ...room, gameType: 'ESTIMATION', ruleConfig: { rounds: 'many' } }),
    ).toThrow();
  });
});
