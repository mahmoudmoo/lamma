import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';

import {
  FriendEvent,
  FriendRequestSchema,
  FriendSchema,
  PresenceServerEvent,
  PresenceSnapshotPayloadSchema,
  PresenceUpdatePayloadSchema,
  ROOMS_NAMESPACE,
  SendFriendRequestResultSchema,
  type PresenceUpdatePayload,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { PRESENCE_GRACE } from '../../src/presence/presence.service';
import { useTestDatabase } from '../db';
import { createFriendship, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

/** A short grace period, so the offline path runs in real time. */
const GRACE_MS = 400;
/** How long a test waits to be sure an event did NOT arrive. */
const QUIET_MS = 150;

interface Player {
  id: string;
  auth: string;
  token: string;
}

describe('Presence gateway (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;
  let base: string;
  const sockets: ClientSocket[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(PRESENCE_GRACE)
      .useValue(GRACE_MS)
      .compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    base = `http://127.0.0.1:${String(port)}`;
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

  async function player(): Promise<Player> {
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    const token = app.get(TokenService).signAccessToken(user.id);
    return { id: user.id, auth: `Bearer ${token}`, token };
  }

  function open(token: string | undefined, namespace = '/'): ClientSocket {
    const socket = io(`${base}${namespace}`, {
      transports: ['websocket'],
      reconnection: false,
      forceNew: true,
      auth: token === undefined ? {} : { token },
    });
    sockets.push(socket);
    return socket;
  }

  /** Connects, and resolves with the snapshot the connection gets first. */
  async function connect(who: Player) {
    const socket = open(who.token);
    const snapshot = new Promise<unknown>((resolve) => {
      socket.once(PresenceServerEvent.SNAPSHOT, resolve);
    });
    await new Promise<void>((resolve, reject) => {
      socket.once('connect', () => {
        resolve();
      });
      socket.once('connect_error', reject);
    });
    return { socket, snapshot: PresenceSnapshotPayloadSchema.parse(await snapshot) };
  }

  function record(socket: ClientSocket, event: string): unknown[] {
    const heard: unknown[] = [];
    socket.on(event, (payload: unknown) => heard.push(payload));
    return heard;
  }

  function updates(socket: ClientSocket): PresenceUpdatePayload[] {
    const heard: PresenceUpdatePayload[] = [];
    socket.on(PresenceServerEvent.UPDATE, (payload: unknown) => {
      heard.push(PresenceUpdatePayloadSchema.parse(payload));
    });
    return heard;
  }

  /** Resolves once `socket` hears `status` for `userId`. */
  function hears(socket: ClientSocket, userId: string, status: string): Promise<void> {
    return new Promise((resolve) => {
      const listener = (payload: unknown) => {
        const update = PresenceUpdatePayloadSchema.parse(payload);
        if (update.userId === userId && update.status === status) {
          socket.off(PresenceServerEvent.UPDATE, listener);
          resolve();
        }
      };
      socket.on(PresenceServerEvent.UPDATE, listener);
    });
  }

  const quiet = (ms = QUIET_MS) => new Promise((resolve) => setTimeout(resolve, ms));

  it('rejects a connection without a valid token', async () => {
    for (const token of [undefined, 'not-a-token']) {
      const socket = open(token);
      const message = await new Promise<string>((resolve) => {
        socket.once('connect_error', (error) => {
          resolve(error.message);
        });
      });
      expect(message).toBe('UNAUTHORIZED');
    }
  });

  it('tells friends, and only friends, when a player comes online', async () => {
    const [me, friend, stranger] = await Promise.all([player(), player(), player()]);
    await createFriendship(db.prisma, me.id, friend.id);
    const friendSide = await connect(friend);
    const strangerSide = await connect(stranger);
    const friendHeard = updates(friendSide.socket);
    const strangerHeard = updates(strangerSide.socket);

    expect(friendSide.snapshot).toEqual({ friends: [{ userId: me.id, status: 'OFFLINE' }] });
    const online = hears(friendSide.socket, me.id, 'ONLINE');
    const mine = await connect(me);
    await online;
    await quiet();

    expect(mine.snapshot).toEqual({ friends: [{ userId: friend.id, status: 'ONLINE' }] });
    expect(friendHeard).toEqual([{ userId: me.id, status: 'ONLINE' }]);
    expect(strangerHeard).toEqual([]);
    const list = await http().get('/friends').set('Authorization', friend.auth).expect(200);
    expect(FriendSchema.array().parse(list.body)).toEqual([
      expect.objectContaining({ id: me.id, presence: 'ONLINE' }),
    ]);
  });

  it('counts every connection, and waits out the grace period before OFFLINE', async () => {
    const [me, friend] = await Promise.all([player(), player()]);
    await createFriendship(db.prisma, me.id, friend.id);
    const friendSide = await connect(friend);
    const heard = updates(friendSide.socket);
    const phone = await connect(me);
    const browser = await connect(me);

    phone.socket.disconnect();
    await quiet(GRACE_MS + QUIET_MS);
    expect(heard).toEqual([{ userId: me.id, status: 'ONLINE' }]);

    const started = Date.now();
    const offline = hears(friendSide.socket, me.id, 'OFFLINE');
    browser.socket.disconnect();
    await quiet(GRACE_MS / 2);
    expect(heard).toHaveLength(1);
    await offline;

    expect(Date.now() - started).toBeGreaterThanOrEqual(GRACE_MS - 50);
    expect(heard).toEqual([
      { userId: me.id, status: 'ONLINE' },
      { userId: me.id, status: 'OFFLINE' },
    ]);
  });

  it('a reconnect inside the grace period never shows the player offline', async () => {
    const [me, friend] = await Promise.all([player(), player()]);
    await createFriendship(db.prisma, me.id, friend.id);
    const friendSide = await connect(friend);
    const heard = updates(friendSide.socket);
    const first = await connect(me);

    first.socket.disconnect();
    await quiet(GRACE_MS / 4);
    await connect(me);
    await quiet(GRACE_MS + QUIET_MS);

    expect(heard).toEqual([{ userId: me.id, status: 'ONLINE' }]);
  });

  it('follows the player into a lobby, a match and back out', async () => {
    const [me, friend] = await Promise.all([player(), player()]);
    await createFriendship(db.prisma, me.id, friend.id);
    const friendSide = await connect(friend);
    await connect(me);
    await quiet();
    const heard = updates(friendSide.socket);

    let next = hears(friendSide.socket, me.id, 'IN_ROOM');
    await http().post('/rooms').set('Authorization', me.auth).expect(201);
    await next;

    const lobby = open(me.token, ROOMS_NAMESPACE);
    await new Promise<void>((resolve) => {
      lobby.once('connect', () => {
        resolve();
      });
    });
    next = hears(friendSide.socket, me.id, 'IN_MATCH');
    expect(await lobby.emitWithAck('room:start', {})).toMatchObject({ ok: true });
    await next;

    next = hears(friendSide.socket, me.id, 'ONLINE');
    expect(await lobby.emitWithAck('room:leave', {})).toMatchObject({ ok: true });
    await next;

    expect(heard.map((update) => update.status)).toEqual(['IN_ROOM', 'IN_MATCH', 'ONLINE']);
    const list = await http().get('/friends').set('Authorization', friend.auth).expect(200);
    expect(FriendSchema.array().parse(list.body)[0]?.presence).toBe('ONLINE');
  });

  it('comes online IN_ROOM when the player already sits in a lobby', async () => {
    const [me, friend] = await Promise.all([player(), player()]);
    await createFriendship(db.prisma, me.id, friend.id);
    await http().post('/rooms').set('Authorization', me.auth).expect(201);
    const friendSide = await connect(friend);

    const inRoom = hears(friendSide.socket, me.id, 'IN_ROOM');
    await connect(me);
    await inRoom;
  });

  it('delivers friend requests and acceptances live, to the right player only', async () => {
    const [me, other, stranger] = await Promise.all([player(), player(), player()]);
    const otherSide = await connect(other);
    const mine = await connect(me);
    const strangerSide = await connect(stranger);
    const strangerHeard = [
      ...[FriendEvent.REQUEST, FriendEvent.ACCEPTED].map((e) => record(strangerSide.socket, e)),
    ];

    const incoming = new Promise((resolve) => otherSide.socket.once(FriendEvent.REQUEST, resolve));
    const sent = await http()
      .post('/friend-requests')
      .set('Authorization', me.auth)
      .send({ toUserId: other.id })
      .expect(201);
    const result = SendFriendRequestResultSchema.parse(sent.body);
    if (result.status !== 'PENDING') {
      throw new Error('expected a pending request');
    }
    expect(FriendRequestSchema.parse(await incoming)).toMatchObject({
      id: result.request.id,
      direction: 'INCOMING',
      user: { id: me.id },
    });

    const accepted = new Promise((resolve) => mine.socket.once(FriendEvent.ACCEPTED, resolve));
    await http()
      .post(`/friend-requests/${result.request.id}/accept`)
      .set('Authorization', other.auth)
      .expect(200);
    expect(FriendSchema.parse(await accepted)).toMatchObject({ id: other.id, presence: 'ONLINE' });

    // From now on they are friends: presence flows both ways.
    const offline = hears(otherSide.socket, me.id, 'OFFLINE');
    mine.socket.disconnect();
    await offline;
    await quiet();
    expect(strangerHeard).toEqual([[], []]);
  });
});
