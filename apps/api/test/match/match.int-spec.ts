import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';

import { verifyDeck } from '@lamma/engine';
import {
  MATCH_NAMESPACE,
  MatchAckSchema,
  MatchClientEvent,
  MatchErrorPayloadSchema,
  MatchEventPayloadSchema,
  MatchServerEvent,
  MatchViewPayloadSchema,
  type MatchAck,
  type MatchErrorPayload,
  type MatchEventPayload,
  type MatchViewPayload,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { RoomStatus } from '../../src/generated/prisma/client';
import { MatchService } from '../../src/match/match.service';
import { MATCH_TIMING, type MatchTiming } from '../../src/match/match.tokens';
import { PresenceRepository } from '../../src/presence/presence.repository';
import { useTestDatabase } from '../db';
import {
  createBotSeat,
  createHumanSeat,
  createMatch,
  createRoom,
  createUser,
  DEFAULT_RULE_CONFIG,
} from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

/** Fast bots and a short turn timer, so timeouts and whole rounds run in real time. */
const TIMING: MatchTiming = {
  botDelayMinMs: 2,
  botDelayMaxMs: 6,
  betweenRoundsMs: 5,
  turnTimeoutMs: 400,
};

interface Player {
  id: string;
  token: string;
}

interface Client {
  socket: ClientSocket;
  views: MatchViewPayload[];
  events: MatchEventPayload[];
  errors: MatchErrorPayload[];
}

function at<T>(items: readonly T[], index: number): T {
  const item = items.at(index);
  if (item === undefined) throw new Error(`Nothing at ${String(index)}`);
  return item;
}

function waitFor(check: () => boolean, timeoutMs = 10_000): Promise<void> {
  const started = Date.now();
  return new Promise((resolve, reject) => {
    const tick = () => {
      if (check()) {
        resolve();
      } else if (Date.now() - started > timeoutMs) {
        reject(new Error('Timed out waiting'));
      } else {
        setTimeout(tick, 10);
      }
    };
    tick();
  });
}

describe('Match gateway (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;
  let base: string;
  const sockets: ClientSocket[] = [];

  async function boot(): Promise<void> {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MATCH_TIMING)
      .useValue(TIMING)
      .compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    base = `http://127.0.0.1:${String(port)}`;
  }

  beforeAll(boot);

  afterEach(() => {
    for (const socket of sockets.splice(0)) {
      socket.disconnect();
    }
  });

  afterAll(async () => {
    await app.close();
  });

  async function player(): Promise<Player> {
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    return { id: user.id, token: app.get(TokenService).signAccessToken(user.id) };
  }

  /** A room in play with these seats (a player or null for a bot) and its live match. */
  async function liveMatch(seats: (Player | null)[], rounds = 18) {
    const host = seats.find((seat) => seat !== null) ?? (await player());
    const room = await createRoom(db.prisma, host.id, {
      status: RoomStatus.PLAYING,
      ruleConfig: { ...DEFAULT_RULE_CONFIG, rounds },
    });
    for (const [seat, who] of seats.entries()) {
      if (who === null) {
        await createBotSeat(db.prisma, room.id, seat);
      } else {
        await createHumanSeat(db.prisma, room.id, seat, who.id, { ready: true });
      }
    }
    const match = await createMatch(db.prisma, room.id);
    await app.get(MatchService).start(match.id);
    return { roomId: room.id, matchId: match.id };
  }

  async function connect(who: Player | null): Promise<Client> {
    const socket = io(`${base}${MATCH_NAMESPACE}`, {
      transports: ['websocket'],
      reconnection: false,
      forceNew: true,
      auth: who === null ? {} : { token: who.token },
    });
    sockets.push(socket);
    const client: Client = { socket, views: [], events: [], errors: [] };
    socket.on(MatchServerEvent.VIEW, (payload: unknown) => {
      client.views.push(MatchViewPayloadSchema.parse(payload));
    });
    socket.on(MatchServerEvent.EVENT, (payload: unknown) => {
      client.events.push(MatchEventPayloadSchema.parse(payload));
    });
    socket.on(MatchServerEvent.ERROR, (payload: unknown) => {
      client.errors.push(MatchErrorPayloadSchema.parse(payload));
    });
    await new Promise<void>((resolve, reject) => {
      socket.once('connect', () => {
        resolve();
      });
      socket.once('connect_error', reject);
    });
    return client;
  }

  async function join(client: Client, matchId: string): Promise<MatchAck> {
    return MatchAckSchema.parse(
      await client.socket.emitWithAck(MatchClientEvent.JOIN, { matchId }),
    );
  }

  const last = (client: Client): MatchViewPayload => {
    const view = client.views.at(-1);
    if (view === undefined) throw new Error('No view yet');
    return view;
  };

  it('refuses a connection without a token and a player with no seat', async () => {
    await expect(connect(null)).rejects.toThrow('UNAUTHORIZED');
    const [ali, stranger] = [await player(), await player()];
    const { matchId } = await liveMatch([ali, null, null, null]);
    const client = await connect(stranger);

    await expect(join(client, matchId)).resolves.toMatchObject({
      ok: false,
      error: { code: 'NOT_IN_MATCH' },
    });
    await expect(join(client, randomUUID())).resolves.toMatchObject({
      error: { code: 'MATCH_NOT_FOUND' },
    });
    await expect(join(client, 'nope')).resolves.toMatchObject({
      error: { code: 'VALIDATION_ERROR' },
    });
    // A move for a match this player has no seat in.
    client.socket.emit(MatchClientEvent.ACTION, {
      matchId,
      action: { type: 'PASS' },
      clientSeq: 3,
    });
    await waitFor(() => client.errors.length > 0);
    expect(client.errors[0]).toMatchObject({ clientSeq: 3, code: 'NOT_IN_MATCH' });
    expect(client.views).toEqual([]);
    expect(client.events).toEqual([]);
  });

  it('four players each get only their own hand; a legal move reaches everyone', async () => {
    const players = [await player(), await player(), await player(), await player()];
    const { matchId } = await liveMatch(players);
    const clients = await Promise.all(players.map((who) => connect(who)));
    for (const [seat, client] of clients.entries()) {
      await expect(join(client, matchId)).resolves.toEqual({ ok: true, seat });
    }
    await waitFor(() => clients.every((client) => client.views.length > 0));

    const hands = clients.map((client) => last(client).view.round.hand);
    expect(hands.map((hand) => hand.length)).toEqual([13, 13, 13, 13]);
    expect(new Set(hands.flat()).size).toBe(52);
    for (const [seat, client] of clients.entries()) {
      expect(client.views.every((view) => view.seat === seat)).toBe(true);
      expect(JSON.stringify(client.views)).not.toContain('"hands"');
    }
    // The deal's commitment is out before anyone calls; its deck stays secret until the reveal.
    const dealt = await db.prisma.round.findUniqueOrThrow({
      where: { matchId_number: { matchId, number: 1 } },
    });
    expect(dealt.revealedDeck).toBeNull();
    for (const client of clients) {
      expect(last(client).view.commitment).toBe(dealt.commitment);
    }

    const turn = last(at(clients, 0)).view.round.turn ?? 0;
    const mover = at(clients, turn);
    const waiting = at(clients, (turn + 1) % 4);
    // Out of turn: refused, to that socket only, with its clientSeq.
    waiting.socket.emit(MatchClientEvent.ACTION, {
      matchId,
      action: { type: 'NO_DASH_CALL' },
      clientSeq: 7,
    });
    await waitFor(() => waiting.errors.length > 0);
    expect(waiting.errors[0]).toMatchObject({
      clientSeq: 7,
      code: 'ILLEGAL_ACTION',
      reason: 'NOT_YOUR_TURN',
    });
    // A broken payload is refused before the rules see it.
    mover.socket.emit(MatchClientEvent.ACTION, { matchId, action: { type: 'DEAL' }, clientSeq: 8 });
    await waitFor(() => mover.errors.length > 0);
    expect(mover.errors[0]).toMatchObject({ clientSeq: 8, code: 'VALIDATION_ERROR' });

    const [move] = last(mover).legal;
    mover.socket.emit(MatchClientEvent.ACTION, { matchId, action: move, clientSeq: 1 });
    await waitFor(() => clients.every((client) => last(client).version === 1));
    expect(mover.errors).toHaveLength(1);
    // Every message any client got: a view holds only its own seat's hand, an event none.
    for (const [seat, client] of clients.entries()) {
      for (const view of client.views) {
        expect(view.view.round.hand.every((card) => at(hands, seat).includes(card))).toBe(true);
      }
      expect(JSON.stringify(client.events)).not.toMatch(/"hands?"|"deckOrder"|"salt"/);
    }
    const snapshot = await db.prisma.gameSnapshot.findUniqueOrThrow({ where: { matchId } });
    expect(snapshot.version).toBe(1);
    expect(clients.every((client) => client.events.some((e) => e.version === 1))).toBe(true);
  });

  it('drops a burst of more than 5 moves a second from one player (Standards §10)', async () => {
    const players = [await player(), await player(), await player(), await player()];
    const { matchId } = await liveMatch(players);
    const clients = await Promise.all(players.map((who) => connect(who)));
    for (const client of clients) await join(client, matchId);
    await waitFor(() => clients.every((client) => client.views.length > 0));
    const turn = last(at(clients, 0)).view.round.turn ?? 0;
    const waiting = at(clients, (turn + 1) % 4);

    for (let clientSeq = 0; clientSeq < 6; clientSeq += 1) {
      waiting.socket.emit(MatchClientEvent.ACTION, {
        matchId,
        action: { type: 'NO_DASH_CALL' },
        clientSeq,
      });
    }
    await waitFor(() => waiting.errors.length === 6);
    // The dropped move is refused before it reaches the match, so it can arrive first.
    const bySeq = [...waiting.errors].sort((a, b) => (a.clientSeq ?? 0) - (b.clientSeq ?? 0));
    expect(bySeq.map(({ clientSeq, code }) => [clientSeq, code])).toEqual([
      [0, 'ILLEGAL_ACTION'],
      [1, 'ILLEGAL_ACTION'],
      [2, 'ILLEGAL_ACTION'],
      [3, 'ILLEGAL_ACTION'],
      [4, 'ILLEGAL_ACTION'],
      [5, 'RATE_LIMITED'],
    ]);
  });

  it('plays for a player whose turn timer runs out', async () => {
    const players = [await player(), await player(), await player(), await player()];
    const { matchId } = await liveMatch(players);
    const clients = await Promise.all(players.map((who) => connect(who)));
    for (const client of clients) await join(client, matchId);

    const watcher = at(clients, 0);
    await waitFor(() => watcher.events.some((e) => e.event.type === 'AUTO_PLAYED'), 2000);
    expect(watcher.events.find((e) => e.event.type === 'AUTO_PLAYED')?.event).toMatchObject({
      reason: 'TIMEOUT',
    });
  });

  it('a dropped player is played by their bot, and a reconnect gets the latest view', async () => {
    const ali = await player();
    const { matchId } = await liveMatch([ali, null, null, null]);
    const first = await connect(ali);
    await join(first, matchId);
    first.socket.disconnect();

    // Ali's bot keeps the match moving at bot speed.
    await waitForAsync(async () => (await versionOf(matchId)) >= 8);
    const again = await connect(ali);
    await expect(join(again, matchId)).resolves.toEqual({ ok: true, seat: 0 });
    await waitFor(() => again.views.length > 0);
    expect(last(again).version).toBeGreaterThanOrEqual(8);
    expect(last(again).view.round.hand.length).toBeGreaterThan(0);
  });

  it('plays a whole match to the end: rounds revealed, scores saved, room back in its lobby', async () => {
    const ali = await player();
    const { matchId, roomId } = await liveMatch([ali, null, null, null], 1);
    const client = await connect(ali);
    await join(client, matchId);
    // Away: Ali's bot plays too, so the whole round runs at bot speed.
    client.socket.disconnect();

    await waitForAsync(async () => {
      const match = await db.prisma.match.findUniqueOrThrow({ where: { id: matchId } });
      return match.endedAt !== null;
    }, 20_000);

    const match = await db.prisma.match.findUniqueOrThrow({ where: { id: matchId } });
    expect(match.finalScores).toMatchObject({ totals: expect.any(Array) as unknown });
    const room = await db.prisma.room.findUniqueOrThrow({ where: { id: roomId } });
    expect(room.status).toBe(RoomStatus.LOBBY);
    const rounds = await db.prisma.round.findMany({ where: { matchId } });
    expect(rounds.length).toBe(1);
    for (const round of rounds) {
      expect(round.scores).not.toBeNull();
      expect(
        verifyDeck(round.revealedDeck as number[], round.revealedSalt ?? '', round.commitment),
      ).toBe(true);
    }
    await expect(app.get(PresenceRepository).activityOf(ali.id)).resolves.toBe('IN_ROOM');
    expect(app.get(MatchService).matchOfRoom(roomId)).toBeNull();
  });

  it('a restarted server picks the match up where its snapshot left it', async () => {
    const ali = await player();
    const { matchId, roomId } = await liveMatch([ali, null, null, null]);
    const before = await connect(ali);
    await join(before, matchId);
    before.socket.disconnect();
    await waitForAsync(async () => (await versionOf(matchId)) >= 3);

    await app.close();
    const saved = await versionOf(matchId);
    await boot();

    expect(app.get(MatchService).matchOfRoom(roomId)).toBe(matchId);
    const after = await connect(ali);
    await expect(join(after, matchId)).resolves.toEqual({ ok: true, seat: 0 });
    await waitFor(() => after.views.length > 0);
    expect(last(after).version).toBeGreaterThanOrEqual(saved);
    expect(last(after).gameType).toBe('ESTIMATION');
  });

  async function versionOf(matchId: string): Promise<number> {
    const snapshot = await db.prisma.gameSnapshot.findUnique({ where: { matchId } });
    return snapshot?.version ?? -1;
  }

  async function waitForAsync(check: () => Promise<boolean>, timeoutMs = 10_000): Promise<void> {
    const started = Date.now();
    while (!(await check())) {
      if (Date.now() - started > timeoutMs) throw new Error('Timed out waiting');
      await new Promise((resolve) => setTimeout(resolve, 20));
    }
  }
});
