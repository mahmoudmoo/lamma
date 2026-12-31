import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';

import {
  ApiErrorSchema,
  CreateRoomResultSchema,
  DEFAULT_ROOM_RULES,
  DEFAULT_TARNEEB_RULES,
  LobbyStateSchema,
  MatchStartingPayloadSchema,
  REMATCH_SECONDS,
  ROOMS_NAMESPACE,
  RoomAckSchema,
  RoomClientEvent,
  RoomEventPayloadSchema,
  RoomInviteSchema,
  RoomServerEvent,
  SUPPORTED_GAMES_HEADER,
  type LobbyState,
  type RoomAck,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import { createFriendship, createMatch, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

/** How long a test waits to be sure an event did NOT arrive. */
const QUIET_MS = 150;

/** What an app with a Tarneeb table says when it connects. */
const NEW_GAMES = ['ESTIMATION', 'TARNEEB'];

interface Player {
  id: string;
  username: string;
  auth: string;
  token: string;
}

function errorCode(body: unknown): string {
  return ApiErrorSchema.parse(body).error.code;
}

function okState(ack: RoomAck): LobbyState {
  if (!ack.ok || ack.state === undefined) {
    throw new Error(`expected a lobby state, got ${JSON.stringify(ack)}`);
  }
  return ack.state;
}

function failCode(ack: RoomAck): string {
  if (ack.ok) {
    throw new Error('expected the action to fail');
  }
  return ack.error.code;
}

describe('Rooms and lobby (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;
  let url: string;
  const sockets: ClientSocket[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    url = `http://127.0.0.1:${String(port)}${ROOMS_NAMESPACE}`;
  });

  afterEach(() => {
    for (const socket of sockets.splice(0)) {
      socket.disconnect();
    }
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());

  async function player(username: string | null = `p${randomUUID().slice(0, 8)}`) {
    const user = await createUser(db.prisma, { username });
    const token = app.get(TokenService).signAccessToken(user.id);
    return { id: user.id, username: user.username ?? '', auth: `Bearer ${token}`, token };
  }

  async function connect(who: Player, games?: readonly string[]): Promise<ClientSocket> {
    const socket = io(url, {
      transports: ['websocket'],
      reconnection: false,
      auth: { token: who.token, ...(games === undefined ? {} : { games }) },
    });
    sockets.push(socket);
    await new Promise<void>((resolve, reject) => {
      socket.once('connect', () => {
        resolve();
      });
      socket.once('connect_error', reject);
    });
    return socket;
  }

  async function act(socket: ClientSocket, event: string, payload: unknown = {}): Promise<RoomAck> {
    return RoomAckSchema.parse(await socket.emitWithAck(event, payload));
  }

  function next(socket: ClientSocket, event: string): Promise<unknown> {
    return new Promise((resolve) => {
      socket.once(event, resolve);
    });
  }

  /** Every `event` the socket hears from now on. */
  function record(socket: ClientSocket, event: string): unknown[] {
    const heard: unknown[] = [];
    socket.on(event, (payload: unknown) => heard.push(payload));
    return heard;
  }

  const quiet = () => new Promise((resolve) => setTimeout(resolve, QUIET_MS));

  async function createRoom(host: Player) {
    const res = await http().post('/rooms').set('Authorization', host.auth).expect(201);
    return CreateRoomResultSchema.parse(res.body);
  }

  async function joinByCode(who: Player, code: string): Promise<LobbyState> {
    const res = await http()
      .post('/rooms/join')
      .set('Authorization', who.auth)
      .send({ code })
      .expect(200);
    return LobbyStateSchema.parse(res.body);
  }

  /** A host with a subscribed socket in a fresh lobby. */
  async function hostedLobby() {
    const host = await player();
    const room = await createRoom(host);
    const socket = await connect(host);
    okState(await act(socket, RoomClientEvent.JOIN, { roomId: room.id }));
    return { host, room, socket };
  }

  /** A player who joined `code` and subscribed a socket to the room. */
  async function guest(code: string, roomId: string) {
    const who = await player();
    await joinByCode(who, code);
    const socket = await connect(who);
    okState(await act(socket, RoomClientEvent.JOIN, { roomId }));
    return { who, socket };
  }

  describe('REST', () => {
    it.each([
      ['post', '/rooms'],
      ['post', '/rooms/join'],
      ['get', `/rooms/${randomUUID()}`],
      ['get', '/invites'],
    ] as const)('401 %s %s without a token', async (method, path) => {
      const res = await (method === 'get' ? http().get(path) : http().post(path)).expect(401);
      expect(errorCode(res.body)).toBe('UNAUTHORIZED');
    });

    it('POST /rooms opens a lobby with the host ready in seat 0 and three empty seats', async () => {
      const host = await player();
      const { id, code } = await createRoom(host);

      expect(code).toMatch(/^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/);
      const res = await http().get(`/rooms/${id}`).set('Authorization', host.auth).expect(200);
      const state = LobbyStateSchema.parse(res.body);
      expect(state).toMatchObject({ id, code, status: 'LOBBY', hostId: host.id });
      expect(state.rules).toEqual(DEFAULT_ROOM_RULES);
      expect(state.seats.map((s) => s.kind)).toEqual(['HUMAN', 'EMPTY', 'EMPTY', 'EMPTY']);
      expect(state.seats[0]).toMatchObject({ user: { id: host.id }, ready: true });
    });

    it('POST /rooms without a game (an older app) opens an Estimation room', async () => {
      const bodies = [undefined, {}, { gameType: 'ESTIMATION' }];
      for (const body of bodies) {
        const host = await player();
        const res = await http()
          .post('/rooms')
          .set('Authorization', host.auth)
          .send(body)
          .expect(201);
        const { id } = CreateRoomResultSchema.parse(res.body);
        const lobby = await http().get(`/rooms/${id}`).set('Authorization', host.auth).expect(200);
        expect(LobbyStateSchema.parse(lobby.body).gameType).toBe('ESTIMATION');
      }
    });

    it('400 for a game that does not exist, and no room opens', async () => {
      const host = await player();
      for (const gameType of ['tarneeb', 'TRIX', 'estimation', null]) {
        const res = await http()
          .post('/rooms')
          .set('Authorization', host.auth)
          .send({ gameType })
          .expect(400);
        expect(errorCode(res.body)).toBe('VALIDATION_ERROR');
      }
      await expect(db.prisma.room.count()).resolves.toBe(0);
    });

    it('409 ALREADY_IN_ROOM: one open room per player, hosting or seated', async () => {
      const host = await player();
      const { code } = await createRoom(host);
      const res = await http().post('/rooms').set('Authorization', host.auth).expect(409);
      expect(errorCode(res.body)).toBe('ALREADY_IN_ROOM');

      const other = await player();
      await createRoom(other);
      const join = await http()
        .post('/rooms/join')
        .set('Authorization', other.auth)
        .send({ code })
        .expect(409);
      expect(errorCode(join.body)).toBe('ALREADY_IN_ROOM');
    });

    it('Dec 31: GET /rooms/mine names the open room, with the match it plays', async () => {
      const host = await player();
      const none = await http().get('/rooms/mine').set('Authorization', host.auth).expect(200);
      expect(none.body).toEqual({ room: null });

      const { id, code } = await createRoom(host);
      const lobby = await http().get('/rooms/mine').set('Authorization', host.auth).expect(200);
      expect(lobby.body).toEqual({
        room: { id, code, status: 'LOBBY', gameType: 'ESTIMATION', matchId: null },
      });

      const { id: matchId } = await createMatch(db.prisma, id);
      await db.prisma.room.update({ where: { id }, data: { status: 'PLAYING' } });
      const playing = await http().get('/rooms/mine').set('Authorization', host.auth).expect(200);
      expect(playing.body).toEqual({
        room: { id, code, status: 'PLAYING', gameType: 'ESTIMATION', matchId },
      });
      // Still in a match: opening another room asks first, so the app can offer to go back.
      const again = await http().post('/rooms').set('Authorization', host.auth).expect(409);
      expect(errorCode(again.body)).toBe('ALREADY_IN_ROOM');
    });

    it('Dec 31: the lobby a finished match left a player in does not stop them opening or joining another', async () => {
      const host = await player();
      const { id: oldRoom } = await createRoom(host);
      const other = await player();
      const { code: otherCode } = await createRoom(other);
      await createMatch(db.prisma, oldRoom, {
        endedAt: new Date(),
        finalScores: { totals: [0, 0, 0, 0], ranking: [] },
      });

      // Back in the old room's lobby after the match: joining another room leaves it.
      const joined = await http()
        .post('/rooms/join')
        .set('Authorization', host.auth)
        .send({ code: otherCode })
        .expect(200);
      const seats = (joined.body as LobbyState).seats;
      expect(seats.some((seat) => seat.kind === 'HUMAN' && seat.user.id === host.id)).toBe(true);
      const old = await db.prisma.room.findUniqueOrThrow({
        where: { id: oldRoom },
        include: { seats: true },
      });
      expect(old.seats.some((seat) => seat.userId === host.id)).toBe(false);
      const mine = await http().get('/rooms/mine').set('Authorization', host.auth).expect(200);
      expect((mine.body as { room: { code: string } }).room.code).toBe(otherCode);
    });

    it('two rooms opened at the same moment by one player: only one exists', async () => {
      const host = await player();
      const results = await Promise.all([
        http().post('/rooms').set('Authorization', host.auth),
        http().post('/rooms').set('Authorization', host.auth),
      ]);
      expect(results.map((r) => r.status).sort()).toEqual([201, 409]);
      expect(await db.prisma.room.count({ where: { hostId: host.id } })).toBe(1);
    });

    it('403 before the player has picked a username', async () => {
      const nameless = await player(null);
      const res = await http().post('/rooms').set('Authorization', nameless.auth).expect(403);
      expect(errorCode(res.body)).toBe('FORBIDDEN');
    });

    it('GET /rooms/:id is 404 for anyone not seated, and 400 for a bad id', async () => {
      const host = await player();
      const { id } = await createRoom(host);
      const stranger = await player();

      const res = await http().get(`/rooms/${id}`).set('Authorization', stranger.auth).expect(404);
      expect(errorCode(res.body)).toBe('NOT_FOUND');
      await http().get('/rooms/nope').set('Authorization', stranger.auth).expect(400);
    });

    it('POST /rooms/join takes the first empty seat; the code is case-insensitive', async () => {
      const host = await player();
      const { id, code } = await createRoom(host);
      const joiner = await player();

      const state = await joinByCode(joiner, ` ${code.toLowerCase()} `);

      expect(state.id).toBe(id);
      expect(state.seats[1]).toMatchObject({
        kind: 'HUMAN',
        user: { id: joiner.id },
        ready: false,
      });
      // Joining again is harmless.
      await expect(joinByCode(joiner, code)).resolves.toMatchObject({ id });
    });

    it('a joiner replaces a bot when no seat is empty', async () => {
      const host = await player();
      const { id, code } = await createRoom(host);
      for (const seat of [1, 2, 3]) {
        await db.prisma.roomSeat.update({
          where: { roomId_seat: { roomId: id, seat } },
          data: { isBot: true, botLevel: 'EASY', ready: true },
        });
      }
      const joiner = await player();

      const state = await joinByCode(joiner, code);

      expect(state.seats.map((s) => s.kind)).toEqual(['HUMAN', 'HUMAN', 'BOT', 'BOT']);
    });

    it('404 for an unknown code, 400 for a malformed one', async () => {
      const joiner = await player();
      const res = await http()
        .post('/rooms/join')
        .set('Authorization', joiner.auth)
        .send({ code: 'ZZZZZZ' })
        .expect(404);
      expect(errorCode(res.body)).toBe('NOT_FOUND');
      const bad = await http()
        .post('/rooms/join')
        .set('Authorization', joiner.auth)
        .send({ code: 'AB' })
        .expect(400);
      expect(errorCode(bad.body)).toBe('VALIDATION_ERROR');
    });

    it('409 ROOM_FULL with four players, even when two race for the last seat', async () => {
      const host = await player();
      const { code } = await createRoom(host);
      await joinByCode(await player(), code);
      await joinByCode(await player(), code);
      const [a, b] = [await player(), await player()];

      const results = await Promise.all(
        [a, b].map((who) =>
          http().post('/rooms/join').set('Authorization', who.auth).send({ code }),
        ),
      );

      expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
      const loser = results.find((r) => r.status === 409);
      expect(errorCode(loser?.body)).toBe('ROOM_FULL');
    });

    it('409 ROOM_STARTED once the match is on', async () => {
      const host = await player();
      const { id, code } = await createRoom(host);
      await db.prisma.room.update({ where: { id }, data: { status: 'PLAYING' } });

      const res = await http()
        .post('/rooms/join')
        .set('Authorization', (await player()).auth)
        .send({ code })
        .expect(409);
      expect(errorCode(res.body)).toBe('ROOM_STARTED');
    });
  });

  describe('invitations', () => {
    it('only friends can be invited; a friend hears invite:received and can accept', async () => {
      const { host, room, socket } = await hostedLobby();
      const friend = await player();
      const stranger = await player();
      await createFriendship(db.prisma, host.id, friend.id);
      const friendSocket = await connect(friend);
      const strangerSocket = await connect(stranger);
      const strangerHeard = record(strangerSocket, RoomServerEvent.INVITE_RECEIVED);

      expect(
        failCode(await act(socket, RoomClientEvent.INVITE, { userIds: [friend.id, stranger.id] })),
      ).toBe('NOT_FRIENDS');

      const received = next(friendSocket, RoomServerEvent.INVITE_RECEIVED);
      expect(await act(socket, RoomClientEvent.INVITE, { userIds: [friend.id] })).toEqual({
        ok: true,
      });
      const invite = RoomInviteSchema.parse(await received);
      expect(invite).toMatchObject({ roomId: room.id, from: { id: host.id } });

      const listed = await http().get('/invites').set('Authorization', friend.auth).expect(200);
      expect(
        RoomInviteSchema.array()
          .parse(listed.body)
          .map((i) => i.roomId),
      ).toEqual([room.id]);

      const hostHears = next(socket, RoomServerEvent.STATE);
      const accepted = okState(
        await act(friendSocket, RoomClientEvent.INVITE_RESPOND, { roomId: room.id, accept: true }),
      );
      expect(accepted.seats[1]).toMatchObject({ kind: 'HUMAN', user: { id: friend.id } });
      expect(LobbyStateSchema.parse(await hostHears).seats[1]).toMatchObject({
        user: { id: friend.id },
      });
      const after = await http().get('/invites').set('Authorization', friend.auth).expect(200);
      expect(after.body).toEqual([]);

      await quiet();
      expect(strangerHeard).toEqual([]);
    });

    it('declining drops the invitation; accepting one you do not have is 404', async () => {
      const { host, room, socket } = await hostedLobby();
      const friend = await player();
      await createFriendship(db.prisma, host.id, friend.id);
      const friendSocket = await connect(friend);
      await act(socket, RoomClientEvent.INVITE, { userIds: [friend.id] });

      expect(
        await act(friendSocket, RoomClientEvent.INVITE_RESPOND, { roomId: room.id, accept: false }),
      ).toEqual({ ok: true });
      expect(
        failCode(
          await act(friendSocket, RoomClientEvent.INVITE_RESPOND, {
            roomId: room.id,
            accept: true,
          }),
        ),
      ).toBe('NOT_FOUND');
    });
  });

  // LAM-74: the phones that have the app today send neither the header nor `auth.games`.
  describe('an app installed before Tarneeb', () => {
    const NEW_APP = { [SUPPORTED_GAMES_HEADER]: 'ESTIMATION,TARNEEB' };

    it('is told to update, takes no seat and hears nothing of a Tarneeb room', async () => {
      const [host, old] = [await player(), await player()];
      await createFriendship(db.prisma, host.id, old.id);
      const opened = await http()
        .post('/rooms')
        .set('Authorization', host.auth)
        .set(NEW_APP)
        .send({ gameType: 'TARNEEB' })
        .expect(201);
      const { id, code } = CreateRoomResultSchema.parse(opened.body);
      const [hostSocket, oldSocket] = [await connect(host, NEW_GAMES), await connect(old)];
      expect(okState(await act(hostSocket, RoomClientEvent.JOIN, { roomId: id }))).toMatchObject({
        gameType: 'TARNEEB',
        rules: DEFAULT_TARNEEB_RULES,
      });
      const heard = record(oldSocket, RoomServerEvent.STATE);

      const create = await http()
        .post('/rooms')
        .set('Authorization', old.auth)
        .send({ gameType: 'TARNEEB' })
        .expect(409);
      expect(errorCode(create.body)).toBe('APP_UPDATE_REQUIRED');
      const byCode = await http()
        .post('/rooms/join')
        .set('Authorization', old.auth)
        .send({ code })
        .expect(409);
      expect(errorCode(byCode.body)).toBe('APP_UPDATE_REQUIRED');

      // The invitation has the shape the old app reads; accepting it is what fails.
      const received = next(oldSocket, RoomServerEvent.INVITE_RECEIVED);
      await act(hostSocket, RoomClientEvent.INVITE, { userIds: [old.id] });
      RoomInviteSchema.parse(await received);
      const respond = (accept: boolean) =>
        act(oldSocket, RoomClientEvent.INVITE_RESPOND, { roomId: id, accept });
      expect(failCode(await respond(true))).toBe('APP_UPDATE_REQUIRED');
      expect(failCode(await respond(true))).toBe('APP_UPDATE_REQUIRED');
      await expect(db.prisma.roomSeat.count({ where: { userId: old.id } })).resolves.toBe(0);

      await act(hostSocket, RoomClientEvent.ADD_BOT, { seat: 1 });
      await quiet();
      expect(heard).toEqual([]);

      // Once updated, the same invitation still works.
      const updated = await connect(old, NEW_GAMES);
      const seated = okState(
        await act(updated, RoomClientEvent.INVITE_RESPOND, { roomId: id, accept: true }),
      );
      expect(seated).toMatchObject({ id, gameType: 'TARNEEB' });
    });

    it('can still decline, and leave a Tarneeb room its player joined with a newer app', async () => {
      const [host, old] = [await player(), await player()];
      await createFriendship(db.prisma, host.id, old.id);
      const opened = await http()
        .post('/rooms')
        .set('Authorization', host.auth)
        .set(NEW_APP)
        .send({ gameType: 'TARNEEB' })
        .expect(201);
      const { id, code } = CreateRoomResultSchema.parse(opened.body);
      const [hostSocket, oldSocket] = [await connect(host, NEW_GAMES), await connect(old)];
      await act(hostSocket, RoomClientEvent.INVITE, { userIds: [old.id] });
      await expect(
        act(oldSocket, RoomClientEvent.INVITE_RESPOND, { roomId: id, accept: false }),
      ).resolves.toEqual({ ok: true });

      await http()
        .post('/rooms/join')
        .set('Authorization', old.auth)
        .set(NEW_APP)
        .send({ code })
        .expect(200);
      const lobby = await http().get(`/rooms/${id}`).set('Authorization', old.auth).expect(409);
      expect(errorCode(lobby.body)).toBe('APP_UPDATE_REQUIRED');
      expect(failCode(await act(oldSocket, RoomClientEvent.JOIN, { roomId: id }))).toBe(
        'APP_UPDATE_REQUIRED',
      );
      await expect(act(oldSocket, RoomClientEvent.LEAVE)).resolves.toEqual({ ok: true });
      // Free again: an Estimation room opens as always.
      await createRoom(old);
    });
  });

  describe('lobby events', () => {
    it('refuses a burst of more than 20 lobby events in 10 s from one player (LAM-67)', async () => {
      const { room } = await hostedLobby();
      const { who, socket } = await guest(room.code, room.id);
      const second = await connect(who);

      // room:join above spent one; 19 more fill the budget, across two connections.
      const acks = await Promise.all(
        Array.from({ length: 19 }, (_, i) =>
          act(i % 2 === 0 ? socket : second, RoomClientEvent.READY, { ready: i % 2 === 0 }),
        ),
      );
      expect(acks.every((ack) => ack.ok)).toBe(true);
      expect(failCode(await act(second, RoomClientEvent.READY, { ready: true }))).toBe(
        'RATE_LIMITED',
      );
    });

    it('a non-member can neither subscribe to a room nor hear its events', async () => {
      const { room, socket } = await hostedLobby();
      const stranger = await player();
      const strangerSocket = await connect(stranger);
      const heard = record(strangerSocket, RoomServerEvent.STATE);

      expect(failCode(await act(strangerSocket, RoomClientEvent.JOIN, { roomId: room.id }))).toBe(
        'NOT_FOUND',
      );
      okState(await act(socket, RoomClientEvent.ADD_BOT, { seat: 2 }));

      await quiet();
      expect(heard).toEqual([]);
    });

    it('rejects a malformed payload with VALIDATION_ERROR and changes nothing', async () => {
      const { socket } = await hostedLobby();
      expect(failCode(await act(socket, RoomClientEvent.SIT, { seat: 7 }))).toBe(
        'VALIDATION_ERROR',
      );
      expect(failCode(await act(socket, RoomClientEvent.JOIN, { roomId: 'x' }))).toBe(
        'VALIDATION_ERROR',
      );
    });

    it('sit, add and remove bots: seats must be free and bots are the host’s call', async () => {
      const { room, socket } = await hostedLobby();
      const { socket: guestSocket } = await guest(room.code, room.id);

      const moved = okState(await act(guestSocket, RoomClientEvent.SIT, { seat: 3 }));
      expect(moved.seats.map((s) => s.kind)).toEqual(['HUMAN', 'EMPTY', 'EMPTY', 'HUMAN']);
      expect(failCode(await act(guestSocket, RoomClientEvent.SIT, { seat: 0 }))).toBe('SEAT_TAKEN');
      expect(failCode(await act(guestSocket, RoomClientEvent.ADD_BOT, { seat: 1 }))).toBe(
        'NOT_HOST',
      );

      const withBot = okState(
        await act(socket, RoomClientEvent.ADD_BOT, { seat: 1, level: 'EASY' }),
      );
      expect(withBot.seats[1]).toEqual({ seat: 1, kind: 'BOT', level: 'EASY' });
      expect(failCode(await act(socket, RoomClientEvent.ADD_BOT, { seat: 1 }))).toBe('SEAT_TAKEN');
      expect(failCode(await act(socket, RoomClientEvent.REMOVE_BOT, { seat: 2 }))).toBe(
        'NOT_FOUND',
      );
      const without = okState(await act(socket, RoomClientEvent.REMOVE_BOT, { seat: 1 }));
      expect(without.seats[1]).toEqual({ seat: 1, kind: 'EMPTY' });
    });

    it('start is blocked until everyone is ready, then bots fill the seats and the match starts', async () => {
      const { room, socket } = await hostedLobby();
      const { socket: guestSocket } = await guest(room.code, room.id);

      expect(failCode(await act(guestSocket, RoomClientEvent.START))).toBe('NOT_HOST');
      expect(failCode(await act(socket, RoomClientEvent.START))).toBe('PLAYERS_NOT_READY');

      const ready = okState(await act(guestSocket, RoomClientEvent.READY, { ready: true }));
      expect(ready.seats[1]).toMatchObject({ ready: true });

      const guestState = next(guestSocket, RoomServerEvent.STATE);
      const starting = next(guestSocket, RoomServerEvent.MATCH_STARTING);
      const started = okState(await act(socket, RoomClientEvent.START));

      expect(started.status).toBe('PLAYING');
      expect(started.seats.map((s) => s.kind)).toEqual(['HUMAN', 'HUMAN', 'BOT', 'BOT']);
      expect(started.seats[2]).toMatchObject({ level: 'NORMAL' });
      expect(LobbyStateSchema.parse(await guestState).status).toBe('PLAYING');
      const { matchId } = MatchStartingPayloadSchema.parse(await starting);
      await expect(db.prisma.match.findUnique({ where: { id: matchId } })).resolves.toMatchObject({
        roomId: room.id,
      });
      // Who sat where is kept with the match, for its history.
      const players = await db.prisma.matchPlayer.findMany({
        where: { matchId },
        orderBy: { seat: 'asc' },
      });
      expect(players.map((p) => [p.seat, p.userId !== null, p.botLevel])).toEqual([
        [0, true, null],
        [1, true, null],
        [2, false, 'NORMAL'],
        [3, false, 'NORMAL'],
      ]);
      expect(failCode(await act(socket, RoomClientEvent.SIT, { seat: 3 }))).toBe('ROOM_STARTED');
    });

    it('house rules: the host changes them in the lobby, Ready is cleared, the match keeps them', async () => {
      const { room, socket } = await hostedLobby();
      const { socket: guestSocket } = await guest(room.code, room.id);
      const nine = {
        ...DEFAULT_ROOM_RULES,
        rounds: 9,
        minCall: 5,
        riskRule: false,
        scoring: { ...DEFAULT_ROOM_RULES.scoring, exactBase: 20 },
      };

      expect(
        failCode(await act(guestSocket, RoomClientEvent.SET_RULES, { ruleConfig: nine })),
      ).toBe('NOT_HOST');
      expect(
        failCode(
          await act(socket, RoomClientEvent.SET_RULES, { ruleConfig: { ...nine, rounds: 31 } }),
        ),
      ).toBe('VALIDATION_ERROR');
      // Another game's rules are not this room's.
      expect(
        failCode(
          await act(socket, RoomClientEvent.SET_RULES, {
            ruleConfig: { target: 41, turnSeconds: 30 },
          }),
        ),
      ).toBe('VALIDATION_ERROR');
      okState(await act(guestSocket, RoomClientEvent.READY, { ready: true }));

      const heard = next(guestSocket, RoomServerEvent.STATE);
      const changed = okState(await act(socket, RoomClientEvent.SET_RULES, { ruleConfig: nine }));
      expect(changed.rules).toEqual(nine);
      expect(changed.seats[0]).toMatchObject({ ready: true });
      expect(changed.seats[1]).toMatchObject({ ready: false });
      expect(LobbyStateSchema.parse(await heard).rules).toEqual(nine);

      okState(await act(guestSocket, RoomClientEvent.READY, { ready: true }));
      const starting = next(guestSocket, RoomServerEvent.MATCH_STARTING);
      okState(await act(socket, RoomClientEvent.START));
      const { matchId } = MatchStartingPayloadSchema.parse(await starting);
      expect(
        failCode(await act(socket, RoomClientEvent.SET_RULES, { ruleConfig: DEFAULT_ROOM_RULES })),
      ).toBe('ROOM_STARTED');

      // The match plays the rules it started with: they are in its snapshot, not read from the room.
      let snapshot = null;
      for (let tries = 0; snapshot === null && tries < 50; tries++) {
        snapshot = await db.prisma.gameSnapshot.findUnique({ where: { matchId } });
        if (snapshot === null) await quiet();
      }
      expect(snapshot?.state).toMatchObject({
        match: { config: { rounds: 9, minCall: 5, riskRule: false, scoring: { exactBase: 20 } } },
      });
    });

    it('rematch: the same table plays again once everyone is ready again', async () => {
      const { room, socket } = await hostedLobby();
      const { who, socket: guestSocket } = await guest(room.code, room.id);
      // Only after a match that was played to its end.
      expect(failCode(await act(socket, RoomClientEvent.REMATCH))).toBe('NOT_FOUND');
      await createMatch(db.prisma, room.id, {
        endedAt: new Date(),
        finalScores: { totals: [0, 0, 0, 0], ranking: [] },
      });

      expect(failCode(await act(guestSocket, RoomClientEvent.REMATCH))).toBe('NOT_HOST');
      const before = Date.now();
      const waiting = okState(await act(socket, RoomClientEvent.REMATCH));
      expect(waiting.status).toBe('LOBBY');
      const until = Date.parse(waiting.rematchUntil ?? '');
      expect(until - before).toBeGreaterThan(REMATCH_SECONDS * 1000 - 2000);
      expect(until - before).toBeLessThanOrEqual(REMATCH_SECONDS * 1000 + 100);

      const starting = next(socket, RoomServerEvent.MATCH_STARTING);
      const started = okState(await act(guestSocket, RoomClientEvent.READY, { ready: true }));

      expect(started).toMatchObject({
        status: 'PLAYING',
        gameType: 'ESTIMATION',
        rematchUntil: null,
      });
      const { matchId } = MatchStartingPayloadSchema.parse(await starting);
      await expect(
        db.prisma.match.findUniqueOrThrow({ where: { id: matchId }, select: { gameType: true } }),
      ).resolves.toEqual({ gameType: 'ESTIMATION' });
      const players = await db.prisma.matchPlayer.findMany({ where: { matchId, userId: who.id } });
      expect(players).toHaveLength(1);
    });

    it('the host can kick before the start; the kicked player hears room:kicked and nothing after', async () => {
      const { room, socket } = await hostedLobby();
      const { who, socket: guestSocket } = await guest(room.code, room.id);
      const kickedEvent = next(guestSocket, RoomServerEvent.KICKED);

      expect(failCode(await act(guestSocket, RoomClientEvent.KICK, { userId: who.id }))).toBe(
        'NOT_HOST',
      );
      const state = okState(await act(socket, RoomClientEvent.KICK, { userId: who.id }));

      expect(state.seats[1]).toEqual({ seat: 1, kind: 'EMPTY' });
      expect(RoomEventPayloadSchema.parse(await kickedEvent)).toEqual({ roomId: room.id });
      const heard = record(guestSocket, RoomServerEvent.STATE);
      okState(await act(socket, RoomClientEvent.ADD_BOT, { seat: 3 }));
      await quiet();
      expect(heard).toEqual([]);
    });

    it('a leaving host passes the room to the next player, who is ready to start', async () => {
      const { host, room, socket } = await hostedLobby();
      const { who, socket: guestSocket } = await guest(room.code, room.id);
      const guestState = next(guestSocket, RoomServerEvent.STATE);

      expect(await act(socket, RoomClientEvent.LEAVE)).toEqual({ ok: true });

      const state = LobbyStateSchema.parse(await guestState);
      expect(state.hostId).toBe(who.id);
      expect(state.status).toBe('LOBBY');
      expect(state.seats[1]).toMatchObject({ user: { id: who.id }, ready: true });
      expect(state.seats[0]).toEqual({ seat: 0, kind: 'EMPTY' });
      // The old host is free to open another room.
      await createRoom(host);
    });

    it('the last player leaving closes the room', async () => {
      const { room, socket } = await hostedLobby();
      okState(await act(socket, RoomClientEvent.ADD_BOT, { seat: 1 }));
      const closed = next(socket, RoomServerEvent.CLOSED);

      expect(await act(socket, RoomClientEvent.LEAVE)).toEqual({ ok: true });

      expect(RoomEventPayloadSchema.parse(await closed)).toEqual({ roomId: room.id });
      await expect(db.prisma.room.findUnique({ where: { id: room.id } })).resolves.toMatchObject({
        status: 'CLOSED',
      });
      expect(failCode(await act(socket, RoomClientEvent.LEAVE))).toBe('NOT_FOUND');
    });

    it('a player who leaves during the match is replaced by a bot', async () => {
      const { room, socket } = await hostedLobby();
      const { socket: guestSocket } = await guest(room.code, room.id);
      okState(await act(guestSocket, RoomClientEvent.READY, { ready: true }));
      okState(await act(socket, RoomClientEvent.START));
      const hostHears = next(socket, RoomServerEvent.STATE);

      expect(await act(guestSocket, RoomClientEvent.LEAVE)).toEqual({ ok: true });

      const state = LobbyStateSchema.parse(await hostHears);
      expect(state.status).toBe('PLAYING');
      expect(state.seats[1]).toEqual({ seat: 1, kind: 'BOT', level: 'NORMAL' });
    });

    it('shows a HARD bot the database already holds', async () => {
      const { room, socket } = await hostedLobby();
      await db.prisma.roomSeat.update({
        where: { roomId_seat: { roomId: room.id, seat: 3 } },
        data: { isBot: true, botLevel: 'HARD', ready: true },
      });
      const state = okState(await act(socket, RoomClientEvent.JOIN, { roomId: room.id }));
      expect(state.seats[3]).toEqual({ seat: 3, kind: 'BOT', level: 'HARD' });
    });
  });
});
