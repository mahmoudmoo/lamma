import { HttpException, Logger } from '@nestjs/common';

import { DEFAULT_ROOM_RULES, DEFAULT_TARNEEB_RULES, type GameType } from '@lamma/shared';

import { RoomStatus } from '../generated/prisma/client';
import { RoomCodeGenerator } from './room-code';
import { RoomsService } from './rooms.service';

import type { FriendsRepository, PublicUserRecord } from '../friends/friends.repository';
import type { MatchService } from '../match/match.service';
import type { PresenceService } from '../presence/presence.service';
import type { RulesService } from '../rules/rules.service';
import type { RoomsEvents } from './rooms.events';
import type {
  MatchSeatPlayer,
  RoomRecord,
  RoomsRepository,
  RoomsTx,
  SeatOccupant,
  SeatRecord,
} from './rooms.repository';

const HOST = '11111111-1111-4111-8111-111111111111';
const NOUR = '22222222-2222-4222-8222-222222222222';
const SAM = '33333333-3333-4333-8333-333333333333';
const ZED = '44444444-4444-4444-8444-444444444444';
const NAMELESS = '55555555-5555-4555-8555-555555555555';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const NOW = new Date('2026-12-18T16:00:00.000Z');

/** What an app installed before LAM-74 can show, and one that knows every game. */
const OLD_APP = ['ESTIMATION'] as const;
const NEW_APP = ['ESTIMATION', 'TARNEEB'] as const;

function user(id: string, username: string): PublicUserRecord {
  return { id, username, displayName: username, avatarUrl: null };
}

const USERS = new Map([
  [HOST, user(HOST, 'mahmoud')],
  [NOUR, user(NOUR, 'nour')],
  [SAM, user(SAM, 'sam')],
  [ZED, user(ZED, 'zed')],
]);

/**
 * A small in-memory database behind the RoomsTx interface, so each rule is tested through the
 * same reads and writes the real repository makes.
 */
class FakeDb {
  rooms = new Map<string, RoomRecord>();
  invites = new Map<string, string>(); // `${roomId}:${toId}` → fromId
  matches: string[] = [];
  /** The game of each created match. */
  games: string[] = [];
  /** Who plays each seat, per created match. */
  players: MatchSeatPlayer[][] = [];
  /** Rooms that have played a match to its end. */
  finished = new Set<string>();
  locks: string[] = [];

  addRoom(seats: SeatOccupant[], overrides: Partial<RoomRecord> = {}): RoomRecord {
    const room: RoomRecord = {
      id: ROOM,
      code: 'ABCDEF',
      hostId: HOST,
      status: RoomStatus.LOBBY,
      gameType: 'ESTIMATION',
      ruleConfig: { ...DEFAULT_ROOM_RULES },
      rematchUntil: null,
      seats: seats.map((occupant, seat) => FakeDb.seat(seat, occupant)),
      ...overrides,
    };
    this.rooms.set(room.id, room);
    return room;
  }

  static seat(seat: number, occupant: SeatOccupant): SeatRecord {
    switch (occupant.kind) {
      case 'EMPTY':
        return { seat, userId: null, isBot: false, botLevel: null, ready: false, user: null };
      case 'HUMAN':
        return {
          seat,
          userId: occupant.userId,
          isBot: false,
          botLevel: null,
          ready: occupant.ready,
          user: USERS.get(occupant.userId) ?? null,
        };
      case 'BOT':
        return {
          seat,
          userId: null,
          isBot: true,
          botLevel: occupant.level,
          ready: true,
          user: null,
        };
    }
  }

  room(id = ROOM): RoomRecord {
    const room = this.rooms.get(id);
    if (room === undefined) throw new Error('no room');
    return room;
  }

  tx(): RoomsTx {
    const clone = (room: RoomRecord): RoomRecord => structuredClone(room);
    const fake = {
      lockRoom: (roomId: string) => {
        this.locks.push(`room:${roomId}`);
        return Promise.resolve();
      },
      lockPlayer: (userId: string) => {
        this.locks.push(`player:${userId}`);
        return Promise.resolve();
      },
      findRoom: (roomId: string) => {
        const room = this.rooms.get(roomId);
        return Promise.resolve(room === undefined ? null : clone(room));
      },
      findRoomIdByCode: (code: string) =>
        Promise.resolve([...this.rooms.values()].find((r) => r.code === code)?.id ?? null),
      openRoomIdOf: (userId: string) =>
        Promise.resolve(
          [...this.rooms.values()].find(
            (r) => r.status !== RoomStatus.CLOSED && r.seats.some((s) => s.userId === userId),
          )?.id ?? null,
        ),
      codeExists: (code: string) =>
        Promise.resolve([...this.rooms.values()].some((r) => r.code === code)),
      createRoom: (hostId: string, code: string, gameType: GameType, rules: object) => {
        const id = `room-${String(this.rooms.size + 1)}`;
        this.addRoom(
          [
            { kind: 'HUMAN', userId: hostId, ready: true },
            { kind: 'EMPTY' },
            { kind: 'EMPTY' },
            { kind: 'EMPTY' },
          ],
          { id, code, hostId, gameType, ruleConfig: rules },
        );
        return Promise.resolve(id);
      },
      setSeat: (roomId: string, seat: number, occupant: SeatOccupant) => {
        this.room(roomId).seats.splice(seat, 1, FakeDb.seat(seat, occupant));
        return Promise.resolve();
      },
      moveSeat: async (
        roomId: string,
        from: number,
        to: number,
        userId: string,
        ready: boolean,
      ) => {
        await fake.setSeat(roomId, from, { kind: 'EMPTY' });
        await fake.setSeat(roomId, to, { kind: 'HUMAN', userId, ready });
      },
      setHost: (roomId: string, hostId: string) => {
        this.room(roomId).hostId = hostId;
        return Promise.resolve();
      },
      setStatus: (roomId: string, status: RoomStatus) => {
        this.room(roomId).status = status;
        return Promise.resolve();
      },
      createMatch: (roomId: string, gameType: string, players: MatchSeatPlayer[]) => {
        this.matches.push(roomId);
        this.games.push(gameType);
        this.players.push(players);
        return Promise.resolve(`match-${String(this.matches.length)}`);
      },
      hasFinishedMatch: (roomId: string) => Promise.resolve(this.finished.has(roomId)),
      setRematchUntil: (roomId: string, until: Date | null) => {
        this.room(roomId).rematchUntil = until;
        return Promise.resolve();
      },
      setRules: (roomId: string, rules: unknown) => {
        this.room(roomId).ruleConfig = rules;
        return Promise.resolve();
      },
      clearReady: (roomId: string, hostId: string) => {
        for (const seat of this.room(roomId).seats) {
          if (seat.userId !== hostId) seat.ready = false;
        }
        return Promise.resolve();
      },
      upsertInvite: (roomId: string, fromId: string, toId: string) => {
        this.invites.set(`${roomId}:${toId}`, fromId);
        return Promise.resolve(NOW);
      },
      hasInvite: (roomId: string, toId: string) =>
        Promise.resolve(this.invites.has(`${roomId}:${toId}`)),
      deleteInvite: (roomId: string, toId: string) => {
        this.invites.delete(`${roomId}:${toId}`);
        return Promise.resolve();
      },
      deleteInvites: (roomId: string) => {
        for (const key of [...this.invites.keys()].filter((k) => k.startsWith(`${roomId}:`))) {
          this.invites.delete(key);
        }
        return Promise.resolve();
      },
    };
    return fake as unknown as RoomsTx;
  }
}

/** Lets fire-and-forget work (`void promise`) finish. */
const flush = () =>
  new Promise<void>((resolve) => {
    setImmediate(resolve);
  });

function setup(codes: string[] = ['NEWONE']) {
  const db = new FakeDb();
  const repository = {
    transaction: jest.fn((work: (tx: RoomsTx) => Promise<unknown>) => work(db.tx())),
    findRoom: jest.fn((id: string) => Promise.resolve(db.rooms.get(id) ?? null)),
    listInvitesFor: jest.fn().mockResolvedValue([]),
    rematchWindows: jest.fn().mockResolvedValue([]),
  };
  const friends = {
    findPublicUser: jest.fn((id: string) => Promise.resolve(USERS.get(id) ?? null)),
    relationsWith: jest.fn().mockResolvedValue({
      friends: new Set([NOUR, SAM]),
      requestSent: new Set(),
      requestReceived: new Set(),
    }),
  };
  const events = {
    state: jest.fn(),
    invite: jest.fn(),
    detach: jest.fn(),
    kicked: jest.fn(),
    closed: jest.fn(),
    replaced: jest.fn(),
    matchStarting: jest.fn(),
  };
  const presence = { refresh: jest.fn().mockResolvedValue(undefined) };
  const ended: ((roomId: string, matchId: string) => void)[] = [];
  const matches = {
    start: jest.fn().mockResolvedValue(undefined),
    playerLeft: jest.fn().mockResolvedValue(undefined),
    onMatchEnded: jest.fn((listener: (roomId: string, matchId: string) => void) => {
      ended.push(listener);
    }),
  };
  const rules = {
    defaultFor: jest.fn().mockResolvedValue({ ruleConfig: DEFAULT_ROOM_RULES, custom: false }),
  };
  const queue = [...codes];
  const generator = new RoomCodeGenerator();
  jest.spyOn(generator, 'next').mockImplementation(() => queue.shift() ?? 'LASTONE');
  const service = new RoomsService(
    repository as unknown as RoomsRepository,
    friends as unknown as FriendsRepository,
    events as unknown as RoomsEvents,
    generator,
    presence as unknown as PresenceService,
    matches as unknown as MatchService,
    rules as unknown as RulesService,
  );
  void service.onModuleInit();
  return { db, repository, friends, events, generator, presence, matches, ended, rules, service };
}

async function rejection(promise: Promise<unknown>): Promise<{ status: number; code: string }> {
  try {
    await promise;
  } catch (error) {
    if (error instanceof HttpException) {
      const body = error.getResponse() as { code: string };
      return { status: error.getStatus(), code: body.code };
    }
    throw error;
  }
  throw new Error('expected a rejection');
}

const human = (userId: string, ready = false): SeatOccupant => ({ kind: 'HUMAN', userId, ready });
const EMPTY: SeatOccupant = { kind: 'EMPTY' };
const bot = (level: 'EASY' | 'NORMAL' = 'NORMAL'): SeatOccupant => ({ kind: 'BOT', level });

describe('RoomsService', () => {
  describe('create', () => {
    it('opens a lobby with the host in seat 0, taking the player lock first', async () => {
      const { db, service } = setup();

      await expect(service.create(HOST, 'ESTIMATION', OLD_APP)).resolves.toEqual({
        id: 'room-1',
        code: 'NEWONE',
      });

      expect(db.locks).toEqual([`player:${HOST}`]);
      expect(db.room('room-1').ruleConfig).toEqual(DEFAULT_ROOM_RULES);
    });

    it("starts with the host's saved default rules (LAM-68)", async () => {
      const { db, rules, service } = setup();
      const mine = { ...DEFAULT_ROOM_RULES, rounds: 9, riskRule: false };
      rules.defaultFor.mockResolvedValueOnce({ ruleConfig: mine, custom: true });

      await service.create(HOST, 'ESTIMATION', OLD_APP);

      expect(rules.defaultFor).toHaveBeenCalledWith(HOST, 'ESTIMATION');
      expect(db.room('room-1').ruleConfig).toEqual(mine);
    });

    it('skips codes that are taken', async () => {
      const { db, service } = setup(['ABCDEF', 'FRESH1']);
      db.addRoom([bot(), bot(), bot(), bot()], { status: RoomStatus.CLOSED });

      await expect(service.create(HOST, 'ESTIMATION', OLD_APP)).resolves.toMatchObject({
        code: 'FRESH1',
      });
    });

    it('gives up after ten taken codes', async () => {
      const { db, service } = setup(Array<string>(10).fill('ABCDEF'));
      db.addRoom([bot(), bot(), bot(), bot()], { status: RoomStatus.CLOSED });

      await expect(service.create(HOST, 'ESTIMATION', OLD_APP)).rejects.toThrow(
        'Could not find an unused room code',
      );
    });

    it('409 ALREADY_IN_ROOM while the player sits in an open room', async () => {
      const { db, service } = setup();
      db.addRoom([human(NOUR), human(HOST), EMPTY, EMPTY], { hostId: NOUR });

      await expect(rejection(service.create(HOST, 'ESTIMATION', OLD_APP))).resolves.toEqual({
        status: 409,
        code: 'ALREADY_IN_ROOM',
      });
    });

    it('403 before the player has a username', async () => {
      const { service } = setup();
      await expect(rejection(service.create(NAMELESS, 'ESTIMATION', OLD_APP))).resolves.toEqual({
        status: 403,
        code: 'FORBIDDEN',
      });
    });
  });

  describe('get', () => {
    it('returns the lobby view to a member', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot('EASY'), EMPTY]);

      const state = await service.get(NOUR, ROOM, OLD_APP);

      expect(state.seats).toEqual([
        { seat: 0, kind: 'HUMAN', user: USERS.get(HOST), ready: true },
        { seat: 1, kind: 'HUMAN', user: USERS.get(NOUR), ready: false },
        { seat: 2, kind: 'BOT', level: 'EASY' },
        { seat: 3, kind: 'EMPTY' },
      ]);
      expect(state.rules).toEqual(DEFAULT_ROOM_RULES);
    });

    it('404 for a stranger and for an unknown room', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);

      await expect(rejection(service.get(ZED, ROOM, OLD_APP))).resolves.toMatchObject({
        status: 404,
      });
      await expect(rejection(service.get(ZED, 'nope', OLD_APP))).resolves.toMatchObject({
        status: 404,
      });
    });
  });

  describe('joinByCode', () => {
    it('takes the first empty seat, locking the player then the room, and broadcasts', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), bot(), EMPTY, EMPTY]);

      const state = await service.joinByCode(NOUR, 'ABCDEF', OLD_APP);

      expect(state.seats[2]).toMatchObject({ kind: 'HUMAN', user: { id: NOUR }, ready: false });
      expect(db.locks).toEqual([`player:${NOUR}`, `room:${ROOM}`]);
      expect(events.state).toHaveBeenCalledWith(state);
    });

    it('replaces a bot when no seat is empty, and drops a pending invitation', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(SAM), bot(), bot('EASY')]);
      db.invites.set(`${ROOM}:${NOUR}`, HOST);

      const state = await service.joinByCode(NOUR, 'ABCDEF', OLD_APP);

      expect(state.seats[2]).toMatchObject({ kind: 'HUMAN', user: { id: NOUR } });
      expect(db.invites.size).toBe(0);
    });

    it('is harmless for a player already in the room, even after the start', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()], { status: RoomStatus.PLAYING });

      await expect(service.joinByCode(NOUR, 'ABCDEF', OLD_APP)).resolves.toMatchObject({
        id: ROOM,
      });
    });

    it.each([
      ['an unknown code', 'ZZZZZZ', {}, 404, 'NOT_FOUND'],
      ['a closed room', 'ABCDEF', { status: RoomStatus.CLOSED }, 404, 'NOT_FOUND'],
      ['a started match', 'ABCDEF', { status: RoomStatus.PLAYING }, 409, 'ROOM_STARTED'],
    ] as const)('refuses %s', async (_label, code, overrides, status, errorCode) => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY], overrides);

      await expect(rejection(service.joinByCode(NOUR, code, OLD_APP))).resolves.toEqual({
        status,
        code: errorCode,
      });
    });

    it('409 ROOM_FULL with four players', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), human(SAM), human(ZED)]);
      const extra = '66666666-6666-4666-8666-666666666666';
      USERS.set(extra, user(extra, 'extra'));

      await expect(rejection(service.joinByCode(extra, 'ABCDEF', OLD_APP))).resolves.toEqual({
        status: 409,
        code: 'ROOM_FULL',
      });
    });

    it('409 ALREADY_IN_ROOM when the player sits in another open room', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);
      db.addRoom([human(NOUR, true), EMPTY, EMPTY, EMPTY], {
        id: 'other',
        code: 'OTHER1',
        hostId: NOUR,
      });

      await expect(rejection(service.joinByCode(NOUR, 'ABCDEF', OLD_APP))).resolves.toEqual({
        status: 409,
        code: 'ALREADY_IN_ROOM',
      });
    });
  });

  describe('invitations', () => {
    it('invites friends who are not seated yet and tells each of them', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), human(SAM), EMPTY, EMPTY]);

      await service.invite(HOST, [NOUR, SAM, NOUR]);

      expect([...db.invites.keys()]).toEqual([`${ROOM}:${NOUR}`]);
      expect(events.invite).toHaveBeenCalledTimes(1);
      expect(events.invite).toHaveBeenCalledWith(NOUR, {
        roomId: ROOM,
        gameType: 'ESTIMATION',
        from: USERS.get(HOST),
        createdAt: NOW.toISOString(),
      });
    });

    it('403 NOT_FRIENDS when any invitee is not a friend, and invites nobody', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);

      await expect(rejection(service.invite(HOST, [NOUR, ZED]))).resolves.toEqual({
        status: 403,
        code: 'NOT_FRIENDS',
      });
      expect(db.invites.size).toBe(0);
      expect(events.invite).not.toHaveBeenCalled();
    });

    it('404 outside a room and 409 once the match started', async () => {
      const { db, service } = setup();
      await expect(rejection(service.invite(HOST, [NOUR]))).resolves.toMatchObject({
        status: 404,
      });
      db.addRoom([human(HOST, true), bot(), bot(), bot()], { status: RoomStatus.PLAYING });
      await expect(rejection(service.invite(HOST, [NOUR]))).resolves.toMatchObject({
        code: 'ROOM_STARTED',
      });
    });

    it('accepting seats the player; declining only drops the invitation', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);
      db.invites.set(`${ROOM}:${NOUR}`, HOST);
      db.invites.set(`${ROOM}:${SAM}`, HOST);

      await expect(service.respondToInvite(SAM, ROOM, false, OLD_APP)).resolves.toBeNull();
      const state = await service.respondToInvite(NOUR, ROOM, true, OLD_APP);

      expect(state?.seats[1]).toMatchObject({ user: { id: NOUR } });
      expect(db.invites.size).toBe(0);
      expect(events.state).toHaveBeenCalledTimes(1);
    });

    it('404 when accepting an invitation the player does not have', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);

      await expect(
        rejection(service.respondToInvite(NOUR, ROOM, true, OLD_APP)),
      ).resolves.toMatchObject({
        status: 404,
      });
    });

    it('lists invitations with ISO dates', async () => {
      const { repository, service } = setup();
      repository.listInvitesFor.mockResolvedValue([
        { roomId: ROOM, gameType: 'ESTIMATION', from: USERS.get(HOST), createdAt: NOW },
      ]);

      await expect(service.listInvites(NOUR)).resolves.toEqual([
        {
          roomId: ROOM,
          gameType: 'ESTIMATION',
          from: USERS.get(HOST),
          createdAt: NOW.toISOString(),
        },
      ]);
    });
  });

  // LAM-74: an app without a Tarneeb table is told to update, and nothing changes in the room.
  describe('an app that does not know the game', () => {
    const TARNEEB = { gameType: 'TARNEEB', ruleConfig: { ...DEFAULT_TARNEEB_RULES } } as const;
    const UPDATE = { status: 409, code: 'APP_UPDATE_REQUIRED' };

    it('can neither open, join, accept nor read a Tarneeb room, and takes no seat', async () => {
      const { db, events, service } = setup();
      await expect(rejection(service.create(ZED, 'TARNEEB', OLD_APP))).resolves.toEqual(UPDATE);
      db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY], TARNEEB);
      db.invites.set(`${ROOM}:${NOUR}`, HOST);

      for (const refused of [
        service.joinByCode(NOUR, 'ABCDEF', OLD_APP),
        service.respondToInvite(NOUR, ROOM, true, OLD_APP),
        service.get(HOST, ROOM, OLD_APP),
      ]) {
        await expect(rejection(refused)).resolves.toEqual(UPDATE);
      }

      expect(db.room().seats.filter((seat) => seat.userId !== null)).toHaveLength(1);
      expect(events.state).not.toHaveBeenCalled();
      // The invitation waits for the update; it can also be declined as always.
      expect(db.invites.size).toBe(1);
      await service.respondToInvite(NOUR, ROOM, false, OLD_APP);
      expect(db.invites.size).toBe(0);
    });

    it('learns nothing about a room it is not in, and can always leave one', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY], TARNEEB);

      await expect(rejection(service.get(ZED, ROOM, OLD_APP))).resolves.toMatchObject({
        status: 404,
      });
      await service.leave(NOUR);
      expect(db.room().seats[1]).toMatchObject({ userId: null });
    });

    it('while an app that knows it plays', async () => {
      const { db, rules, service } = setup();
      rules.defaultFor.mockResolvedValueOnce({ ruleConfig: DEFAULT_TARNEEB_RULES, custom: false });
      await service.create(HOST, 'TARNEEB', NEW_APP);
      expect(rules.defaultFor).toHaveBeenCalledWith(HOST, 'TARNEEB');

      await expect(service.joinByCode(NOUR, 'NEWONE', NEW_APP)).resolves.toMatchObject({
        gameType: 'TARNEEB',
        rules: DEFAULT_TARNEEB_RULES,
      });
      expect(db.room('room-1').ruleConfig).toEqual(DEFAULT_TARNEEB_RULES);
      await service.setReady(NOUR, true);
      await expect(
        rejection(service.setRules(HOST, { ...DEFAULT_ROOM_RULES })),
      ).resolves.toMatchObject({ code: 'VALIDATION_ERROR' });
      await service.setRules(HOST, { ...DEFAULT_TARNEEB_RULES, targetScore: 41 });
      await service.setReady(NOUR, true);
      await service.start(HOST);
      expect(db.games).toEqual(['TARNEEB']);
    });
  });

  describe('seats and bots', () => {
    it('moves a player to an empty seat, keeping their ready flag', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), EMPTY, EMPTY]);

      const state = await service.sit(NOUR, 3);

      expect(state.seats.map((s) => s.kind)).toEqual(['HUMAN', 'EMPTY', 'EMPTY', 'HUMAN']);
      expect(state.seats[3]).toMatchObject({ ready: true });
    });

    it('sitting in your own seat changes nothing; a taken seat is 409 SEAT_TAKEN', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), EMPTY]);

      await expect(service.sit(NOUR, 1)).resolves.toMatchObject({ id: ROOM });
      await expect(rejection(service.sit(NOUR, 2))).resolves.toEqual({
        status: 409,
        code: 'SEAT_TAKEN',
      });
    });

    it('the host adds and removes bots; others get 403 NOT_HOST', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      await expect(rejection(service.addBot(NOUR, 2, 'EASY'))).resolves.toEqual({
        status: 403,
        code: 'NOT_HOST',
      });
      const added = await service.addBot(HOST, 2, 'EASY');
      expect(added.seats[2]).toEqual({ seat: 2, kind: 'BOT', level: 'EASY' });
      await expect(rejection(service.addBot(HOST, 1, 'NORMAL'))).resolves.toMatchObject({
        code: 'SEAT_TAKEN',
      });
      await expect(rejection(service.removeBot(NOUR, 2))).resolves.toMatchObject({
        code: 'NOT_HOST',
      });
      await expect(rejection(service.removeBot(HOST, 3))).resolves.toMatchObject({
        status: 404,
      });
      const removed = await service.removeBot(HOST, 2);
      expect(removed.seats[2]).toEqual({ seat: 2, kind: 'EMPTY' });
    });

    it('a lobby change on a started room is 409 ROOM_STARTED', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()], { status: RoomStatus.PLAYING });

      await expect(rejection(service.setReady(NOUR, true))).resolves.toEqual({
        status: 409,
        code: 'ROOM_STARTED',
      });
    });

    it.each([
      [
        'left',
        (db: FakeDb) => {
          db.room().seats.splice(1, 1, FakeDb.seat(1, EMPTY));
        },
      ],
      [
        'saw the room deleted',
        (db: FakeDb) => {
          db.rooms.clear();
        },
      ],
    ])('404 for a player who %s while waiting for the lock', async (_label, meanwhile) => {
      const { db, repository, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);
      repository.transaction.mockImplementationOnce((work) => {
        const tx = db.tx();
        const lockRoom = tx.lockRoom.bind(tx);
        Object.assign(tx, {
          lockRoom: async (roomId: string) => {
            await lockRoom(roomId);
            meanwhile(db);
          },
        });
        return work(tx);
      });

      await expect(rejection(service.setReady(NOUR, true))).resolves.toMatchObject({
        status: 404,
      });
    });
  });

  describe('kick', () => {
    it('host only, lobby only: empties the seat and tells the player after the commit', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      const state = await service.kick(HOST, NOUR);

      expect(state.seats[1]).toEqual({ seat: 1, kind: 'EMPTY' });
      expect(events.kicked).toHaveBeenCalledWith(NOUR, ROOM);
      expect(events.state.mock.invocationCallOrder[0]).toBeLessThan(
        events.kicked.mock.invocationCallOrder[0] ?? 0,
      );
    });

    it.each([
      ['a guest kicking', NOUR, HOST, 403, 'NOT_HOST'],
      ['the host kicking themselves', HOST, HOST, 400, 'BAD_REQUEST'],
      ['the host kicking a stranger', HOST, ZED, 404, 'NOT_FOUND'],
    ] as const)('refuses %s', async (_label, by, target, status, code) => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      await expect(rejection(service.kick(by, target))).resolves.toEqual({ status, code });
    });
  });

  describe('house rules (LAM-68)', () => {
    const NINE = { ...DEFAULT_ROOM_RULES, rounds: 9, minCall: 5 };

    it('lets the host change them, clears every other Ready and tells the room', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), bot(), human(SAM, true)]);

      const state = await service.setRules(HOST, NINE);

      expect(state.rules).toEqual(NINE);
      expect(db.room(ROOM).ruleConfig).toEqual(NINE);
      expect(state.seats.map((seat) => (seat.kind === 'HUMAN' ? seat.ready : null))).toEqual([
        true,
        false,
        null,
        false,
      ]);
      expect(events.state).toHaveBeenCalledWith(state);
    });

    it.each([
      ['an illegal value', { ...NINE, rounds: 31 }],
      ["another game's rules", { target: 41, turnSeconds: 30 }],
      ['nothing', undefined],
    ])("400 for %s, by the room's own game", async (_label, rules) => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), EMPTY, EMPTY]);

      await expect(rejection(service.setRules(HOST, rules))).resolves.toEqual({
        status: 400,
        code: 'VALIDATION_ERROR',
      });
      expect(db.room(ROOM).ruleConfig).toEqual(DEFAULT_ROOM_RULES);
      expect(db.room(ROOM).seats[1]?.ready).toBe(true);
      expect(events.state).not.toHaveBeenCalled();
    });

    it('403 NOT_HOST for anyone else', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), EMPTY, EMPTY]);

      await expect(rejection(service.setRules(NOUR, NINE))).resolves.toEqual({
        status: 403,
        code: 'NOT_HOST',
      });
      expect(db.room(ROOM).ruleConfig).toEqual(DEFAULT_ROOM_RULES);
    });

    it('409 ROOM_STARTED once the match is under way', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), bot(), bot(), bot()], { status: RoomStatus.PLAYING });

      await expect(rejection(service.setRules(HOST, NINE))).resolves.toEqual({
        status: 409,
        code: 'ROOM_STARTED',
      });
    });
  });

  describe('ready and start', () => {
    it('start waits for every player but the host to be ready', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, false), human(NOUR), EMPTY, EMPTY]);

      await expect(rejection(service.start(NOUR))).resolves.toMatchObject({ code: 'NOT_HOST' });
      await expect(rejection(service.start(HOST))).resolves.toEqual({
        status: 409,
        code: 'PLAYERS_NOT_READY',
      });
      await service.setReady(NOUR, true);
      await expect(service.start(HOST)).resolves.toMatchObject({ status: 'PLAYING' });
    });

    it('fills empty seats with NORMAL bots, opens a match, drops invitations, then says so', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), bot('EASY'), EMPTY, human(NOUR, true)]);
      db.invites.set(`${ROOM}:${SAM}`, HOST);

      const state = await service.start(HOST);

      expect(state.seats).toEqual([
        expect.objectContaining({ kind: 'HUMAN' }),
        { seat: 1, kind: 'BOT', level: 'EASY' },
        { seat: 2, kind: 'BOT', level: 'NORMAL' },
        expect.objectContaining({ kind: 'HUMAN' }),
      ]);
      expect(db.matches).toEqual([ROOM]);
      expect(db.players).toEqual([
        [
          { seat: 0, userId: HOST, botLevel: null },
          { seat: 1, userId: null, botLevel: 'EASY' },
          { seat: 2, userId: null, botLevel: 'NORMAL' },
          { seat: 3, userId: NOUR, botLevel: null },
        ],
      ]);
      expect(db.invites.size).toBe(0);
      expect(events.matchStarting).toHaveBeenCalledWith(ROOM, 'match-1');
      expect(events.state.mock.invocationCallOrder[0]).toBeLessThan(
        events.matchStarting.mock.invocationCallOrder[0] ?? 0,
      );
    });

    it('hands the new match to the match runtime once the start committed', async () => {
      const { db, matches, events, service } = setup();
      db.addRoom([human(HOST, true), bot(), bot(), human(NOUR, true)]);

      await service.start(HOST);

      expect(matches.start).toHaveBeenCalledWith('match-1');
      expect(events.matchStarting.mock.invocationCallOrder[0]).toBeLessThan(
        matches.start.mock.invocationCallOrder[0] ?? 0,
      );
    });
  });

  describe('rematch', () => {
    afterEach(() => {
      jest.useRealTimers();
    });

    it('is for the host, after a finished match', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()]);

      await expect(rejection(service.rematch(NOUR))).resolves.toMatchObject({ code: 'NOT_HOST' });
      await expect(rejection(service.rematch(HOST))).resolves.toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
      db.room().status = RoomStatus.PLAYING;
      db.finished.add(ROOM);
      await expect(rejection(service.rematch(HOST))).resolves.toMatchObject({
        code: 'ROOM_STARTED',
      });
    });

    it('starts at once when nobody else has to confirm', async () => {
      const { db, matches, service } = setup();
      db.addRoom([human(HOST, true), bot(), bot('EASY'), EMPTY]);
      db.finished.add(ROOM);

      await expect(service.rematch(HOST)).resolves.toMatchObject({
        status: 'PLAYING',
        rematchUntil: null,
      });
      expect(matches.start).toHaveBeenCalledWith('match-1');
      expect(db.games).toEqual(['ESTIMATION']);
    });

    it('gives the players 30 seconds and starts once the last one is ready', async () => {
      jest.useFakeTimers({ now: NOW });
      const { db, matches, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), human(SAM), bot()]);
      db.finished.add(ROOM);

      const waiting = await service.rematch(HOST);
      expect(waiting.status).toBe('LOBBY');
      expect(waiting.rematchUntil).toBe(new Date(NOW.getTime() + 30_000).toISOString());
      // Asking again changes nothing.
      await expect(service.rematch(HOST)).resolves.toEqual(waiting);

      await expect(service.setReady(NOUR, true)).resolves.toMatchObject({ status: 'LOBBY' });
      await expect(service.setReady(NOUR, false)).resolves.toMatchObject({ status: 'LOBBY' });
      await service.setReady(NOUR, true);
      await expect(service.setReady(SAM, true)).resolves.toMatchObject({
        status: 'PLAYING',
        rematchUntil: null,
      });
      expect(matches.start).toHaveBeenCalledTimes(1);
      // The window's timer was cleared with the start.
      expect(jest.getTimerCount()).toBe(0);
    });

    it('gives the seat of anyone not ready in time to a bot and starts', async () => {
      jest.useFakeTimers({ now: NOW });
      const { db, events, matches, presence, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), human(SAM), EMPTY]);
      db.finished.add(ROOM);
      await service.rematch(HOST);
      await service.setReady(SAM, true);

      await jest.advanceTimersByTimeAsync(30_000);

      expect(db.room().status).toBe(RoomStatus.PLAYING);
      expect(db.room().rematchUntil).toBeNull();
      expect(db.players.at(-1)).toEqual([
        { seat: 0, userId: HOST, botLevel: null },
        { seat: 1, userId: null, botLevel: 'NORMAL' },
        { seat: 2, userId: SAM, botLevel: null },
        { seat: 3, userId: null, botLevel: 'NORMAL' },
      ]);
      expect(events.replaced).toHaveBeenCalledWith(NOUR, ROOM);
      expect(events.replaced).toHaveBeenCalledTimes(1);
      expect(events.state).toHaveBeenLastCalledWith(expect.objectContaining({ status: 'PLAYING' }));
      expect(events.matchStarting).toHaveBeenCalledWith(ROOM, 'match-1');
      expect(matches.start).toHaveBeenCalledWith('match-1');
      expect(presence.refresh).toHaveBeenCalledWith([NOUR]);
    });

    it('does nothing when the window closes on a room that moved on', async () => {
      jest.useFakeTimers({ now: NOW });
      const { db, events, matches, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()]);
      db.finished.add(ROOM);
      await service.rematch(HOST);
      // The window was moved later (another server took it over), then the room closed.
      db.room().rematchUntil = new Date(NOW.getTime() + 60_000);
      await jest.advanceTimersByTimeAsync(30_000);
      expect(db.room().status).toBe(RoomStatus.LOBBY);
      db.room().status = RoomStatus.CLOSED;
      events.state.mockClear();
      await jest.advanceTimersByTimeAsync(60_000);

      expect(matches.start).not.toHaveBeenCalled();
      expect(events.replaced).not.toHaveBeenCalled();
      expect(events.state).not.toHaveBeenCalled();
    });

    it('logs a rematch that could not start', async () => {
      jest.useFakeTimers({ now: NOW });
      const { db, repository, service } = setup();
      const logError = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()]);
      db.finished.add(ROOM);
      await service.rematch(HOST);
      repository.transaction.mockRejectedValueOnce(new Error('db down'));

      await jest.advanceTimersByTimeAsync(30_000);

      expect(logError).toHaveBeenCalledWith(
        expect.objectContaining({ roomId: ROOM }),
        'Could not start the rematch',
      );
      logError.mockRestore();
    });

    it('picks stored windows back up after a restart, and stops them on shutdown', async () => {
      jest.useFakeTimers({ now: NOW });
      const { db, repository, matches, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()], {
        rematchUntil: new Date(NOW.getTime() + 5_000),
      });
      repository.rematchWindows.mockResolvedValueOnce([
        { id: ROOM, rematchUntil: new Date(NOW.getTime() + 5_000) },
      ]);

      await service.onModuleInit();
      await jest.advanceTimersByTimeAsync(5_000);
      expect(matches.start).toHaveBeenCalledWith('match-1');

      repository.rematchWindows.mockResolvedValueOnce([
        { id: 'other', rematchUntil: new Date(NOW.getTime() + 60_000) },
      ]);
      await service.onModuleInit();
      expect(jest.getTimerCount()).toBe(1);
      service.onModuleDestroy();
      expect(jest.getTimerCount()).toBe(0);
    });

    it('logs stored windows it could not read', async () => {
      const { repository, service } = setup();
      const logError = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
      repository.rematchWindows.mockRejectedValueOnce(new Error('db down'));

      await service.onModuleInit();

      expect(logError).toHaveBeenCalledWith(expect.anything(), 'Could not resume rematch windows');
      logError.mockRestore();
    });
  });

  describe('when a match ends', () => {
    it('sends the room, back in its lobby, to its members', async () => {
      const { db, ended, events } = setup();
      db.addRoom([human(HOST, true), human(NOUR), bot(), bot()]);

      ended.forEach((listener) => {
        listener(ROOM, 'match-1');
      });
      await flush();

      expect(events.state).toHaveBeenCalledWith(expect.objectContaining({ id: ROOM }));
    });

    it('stays quiet for a room that is gone, and logs a failed read', async () => {
      const { repository, ended, events } = setup();
      ended.forEach((listener) => {
        listener('gone', 'match-1');
      });
      await flush();
      repository.findRoom.mockRejectedValueOnce(new Error('db down'));
      ended.forEach((listener) => {
        listener(ROOM, 'match-1');
      });
      await flush();

      expect(events.state).not.toHaveBeenCalled();
    });
  });

  describe('leave', () => {
    it('in the lobby: empties the seat and stops the player hearing the room', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      await service.leave(NOUR);

      expect(db.room().seats[1]).toMatchObject({ userId: null, isBot: false });
      expect(events.detach).toHaveBeenCalledWith(NOUR, ROOM);
      expect(events.state).toHaveBeenCalledWith(expect.objectContaining({ hostId: HOST }));
    });

    it('a leaving host hands the room to the player in the lowest seat, who is ready', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), bot(), human(SAM), human(NOUR)]);

      await service.leave(HOST);

      expect(db.room().hostId).toBe(SAM);
      expect(db.room().seats[2]).toMatchObject({ userId: SAM, ready: true });
      expect(events.closed).not.toHaveBeenCalled();
    });

    it('during a match: a NORMAL bot takes the seat; a new host is not made ready', async () => {
      const { db, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), bot(), bot()], {
        status: RoomStatus.PLAYING,
      });

      await service.leave(HOST);

      expect(db.room().seats[0]).toMatchObject({ isBot: true, botLevel: 'NORMAL' });
      expect(db.room().hostId).toBe(NOUR);
      expect(db.room().status).toBe(RoomStatus.PLAYING);
    });

    it('during a match: tells the runtime, which hands the seat to its bot', async () => {
      const { db, matches, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR, true), bot(), bot()], {
        status: RoomStatus.PLAYING,
      });

      await service.leave(NOUR);

      expect(matches.playerLeft).toHaveBeenCalledWith(ROOM, NOUR);
    });

    it('the last player leaving a match tells the runtime too', async () => {
      const { db, matches, service } = setup();
      db.addRoom([human(HOST, true), bot(), bot(), bot()], { status: RoomStatus.PLAYING });

      await service.leave(HOST);

      expect(db.room().status).toBe(RoomStatus.CLOSED);
      expect(matches.playerLeft).toHaveBeenCalledWith(ROOM, HOST);
    });

    it('in the lobby the runtime never hears of it', async () => {
      const { db, matches, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      await service.leave(NOUR);

      expect(matches.playerLeft).not.toHaveBeenCalled();
    });

    it('the last player leaving closes the room and its invitations', async () => {
      const { db, events, service } = setup();
      db.addRoom([human(HOST, true), bot(), EMPTY, EMPTY]);
      db.invites.set(`${ROOM}:${NOUR}`, HOST);

      await service.leave(HOST);

      expect(db.room().status).toBe(RoomStatus.CLOSED);
      expect(db.invites.size).toBe(0);
      expect(events.closed).toHaveBeenCalledWith(ROOM);
      expect(events.state).not.toHaveBeenCalled();
      expect(events.detach).not.toHaveBeenCalled();
    });

    it('404 outside a room', async () => {
      const { service } = setup();
      await expect(rejection(service.leave(NOUR))).resolves.toMatchObject({ status: 404 });
    });
  });

  it('fails loudly if a room vanishes inside its own lock', async () => {
    const { db, repository, service } = setup();
    db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);
    repository.transaction.mockImplementationOnce((work) => {
      const tx = db.tx();
      const setSeat = tx.setSeat.bind(tx);
      Object.assign(tx, {
        setSeat: async (...args: Parameters<RoomsTx['setSeat']>) => {
          await setSeat(...args);
          db.rooms.clear();
        },
      });
      return work(tx);
    });

    await expect(service.setReady(NOUR, true)).rejects.toThrow('vanished');
  });

  it('fails loudly on a seat number the room does not have', async () => {
    const { db, service } = setup();
    const room = db.addRoom([human(HOST, true), EMPTY, EMPTY, EMPTY]);
    room.seats.pop();

    await expect(service.sit(HOST, 3)).rejects.toThrow('has no seat 3');
  });
  describe('presence', () => {
    it('re-reads presence for whoever joined, was kicked, started playing or left', async () => {
      const { db, presence, service } = setup();
      await service.create(HOST, 'ESTIMATION', OLD_APP);
      expect(presence.refresh).toHaveBeenLastCalledWith([HOST]);

      await service.joinByCode(NOUR, 'NEWONE', OLD_APP);
      expect(presence.refresh).toHaveBeenLastCalledWith([NOUR]);

      await service.kick(HOST, NOUR);
      expect(presence.refresh).toHaveBeenLastCalledWith([NOUR]);

      db.invites.set(`room-1:${SAM}`, HOST);
      await service.respondToInvite(SAM, 'room-1', true, OLD_APP);
      expect(presence.refresh).toHaveBeenLastCalledWith([SAM]);

      await service.setReady(SAM, true);
      await service.start(HOST);
      expect(presence.refresh).toHaveBeenLastCalledWith([HOST, SAM]);

      await service.leave(SAM);
      expect(presence.refresh).toHaveBeenLastCalledWith([SAM]);
    });

    it('leaves presence alone when nobody came or went', async () => {
      const { db, presence, service } = setup();
      db.addRoom([human(HOST, true), human(NOUR), EMPTY, EMPTY]);

      await service.setReady(NOUR, true);
      await service.addBot(HOST, 2, 'EASY');
      await service.respondToInvite(SAM, ROOM, false, OLD_APP);

      expect(presence.refresh).not.toHaveBeenCalled();
    });
  });
});
