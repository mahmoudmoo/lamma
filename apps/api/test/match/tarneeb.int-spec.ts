import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';

import { verifyDeck } from '@lamma/engine';
import {
  CreateRoomResultSchema,
  DEFAULT_TARNEEB_RULES,
  MATCH_NAMESPACE,
  MatchAckSchema,
  MatchClientEvent,
  MatchDetailSchema,
  MatchErrorPayloadSchema,
  MatchEventPayloadSchema,
  MatchHistoryPageSchema,
  MatchServerEvent,
  MatchStartingPayloadSchema,
  MatchViewPayloadSchema,
  ROOMS_NAMESPACE,
  RoomAckSchema,
  RoomClientEvent,
  RoomServerEvent,
  SUPPORTED_GAMES_HEADER,
  TarneebEventSchema,
  type MatchAck,
  type MatchErrorPayload,
  type MatchViewPayload,
  type TarneebEvent,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { RoomStatus } from '../../src/generated/prisma/client';
import { MatchLimiter } from '../../src/match/match.limiter';
import { MatchService } from '../../src/match/match.service';
import { MATCH_TIMING } from '../../src/match/match.tokens';
import { useTestDatabase } from '../db';
import { createBotSeat, createHumanSeat, createMatch, createRoom, createUser } from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

type TarneebView = Extract<MatchViewPayload, { gameType: 'TARNEEB' }>;

interface Player {
  id: string;
  token: string;
}

interface Client {
  seat: number;
  socket: ClientSocket;
  views: TarneebView[];
  events: TarneebEvent[];
  errors: MatchErrorPayload[];
}

/** An app that has a Tarneeb table, as LAM-75 will say it. */
const GAMES = ['ESTIMATION', 'TARNEEB'];
/** No turn runs out while a test looks at the table. */
const NO_TIMEOUT_MS = 60_000;

function at<T>(items: readonly T[], index: number): T {
  const item = items.at(index);
  if (item === undefined) throw new Error(`Nothing at ${String(index)}`);
  return item;
}

async function waitFor(check: () => boolean | Promise<boolean>, timeoutMs = 10_000): Promise<void> {
  const started = Date.now();
  while (!(await check())) {
    if (Date.now() - started > timeoutMs) throw new Error('Timed out waiting');
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
}

const last = (client: Client): TarneebView => at(client.views, -1);

/**
 * Fairness: every message these clients got, checked for what a seat must not know. `connect` has
 * already compared each message with a strict schema, so a hidden field (a hand, the partner's hand,
 * the live deck) can't sit in one unnoticed; this checks that the cards they do hold are their own.
 */
function expectNoHandLeaked(clients: readonly Client[]): void {
  const hands = new Map<string, Map<number, Set<number>>>();
  for (const client of clients) {
    for (const { seat, view, legal } of client.views) {
      expect(seat).toBe(client.seat);
      expect(view.round.seat).toBe(client.seat);
      const deal = hands.get(view.commitment) ?? new Map<number, Set<number>>();
      hands.set(view.commitment, deal);
      const hand = deal.get(seat) ?? new Set<number>();
      deal.set(seat, hand);
      view.round.hand.forEach((card) => hand.add(card));
      for (const action of legal) {
        if (action.type === 'PLAY_CARD') expect(view.round.hand).toContain(action.card);
      }
      // A deck is shown for finished deals only.
      if (view.status === 'IN_ROUND') {
        expect(view.history.map((round) => round.reveal.commitment)).not.toContain(view.commitment);
      }
    }
  }
  expect(hands.size).toBeGreaterThan(0);
  for (const deal of hands.values()) {
    // No card was ever in the hand of two seats: nobody was shown their partner's or a rival's.
    const cards = [...deal.values()].flatMap((hand) => [...hand]);
    expect(new Set(cards).size).toBe(cards.length);
    for (const hand of deal.values()) expect(hand.size).toBeLessThanOrEqual(13);
  }
}

describe('Tarneeb over the realtime API (integration, LAM-74)', () => {
  const db = useTestDatabase(() => app);
  const timing = {
    botDelayMinMs: 1,
    botDelayMaxMs: 3,
    betweenRoundsMs: 5,
    turnTimeoutMs: NO_TIMEOUT_MS,
  };
  let app: INestApplication<App>;
  let base: string;
  const sockets: ClientSocket[] = [];

  async function boot(): Promise<void> {
    // Its clock jumps a second per move, so a scripted player isn't held to 5 moves a second. The
    // limit itself is tested in match.int-spec.ts.
    let now = 0;
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MATCH_TIMING)
      .useValue(timing)
      .overrideProvider(MatchLimiter)
      .useValue(new MatchLimiter(() => (now += 1000)))
      .compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    base = `http://127.0.0.1:${String(port)}`;
  }

  beforeAll(boot);

  afterEach(() => {
    timing.turnTimeoutMs = NO_TIMEOUT_MS;
    for (const socket of sockets.splice(0)) socket.disconnect();
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  const bearer = (who: Player) => `Bearer ${who.token}`;

  async function player(): Promise<Player> {
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    return { id: user.id, token: app.get(TokenService).signAccessToken(user.id) };
  }

  /** A Tarneeb room in play with these seats (null for a bot) and its live match. */
  async function liveMatch(seats: (Player | null)[]) {
    const host = seats.find((seat) => seat !== null) ?? (await player());
    const room = await createRoom(db.prisma, host.id, {
      status: RoomStatus.PLAYING,
      gameType: 'TARNEEB',
      ruleConfig: DEFAULT_TARNEEB_RULES,
    });
    for (const [seat, who] of seats.entries()) {
      if (who === null) await createBotSeat(db.prisma, room.id, seat);
      else await createHumanSeat(db.prisma, room.id, seat, who.id, { ready: true });
    }
    const match = await createMatch(db.prisma, room.id, { gameType: 'TARNEEB' });
    await app.get(MatchService).start(match.id);
    return { roomId: room.id, matchId: match.id };
  }

  async function open(namespace: string, auth: Record<string, unknown>): Promise<ClientSocket> {
    const socket = io(`${base}${namespace}`, {
      transports: ['websocket'],
      reconnection: false,
      forceNew: true,
      auth,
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

  async function join(socket: ClientSocket, matchId: string): Promise<MatchAck> {
    return MatchAckSchema.parse(await socket.emitWithAck(MatchClientEvent.JOIN, { matchId }));
  }

  /** A client at the table. Every message must be exactly what the contract describes. */
  async function sit(who: Player, matchId: string, onView?: (client: Client) => void) {
    const socket = await open(MATCH_NAMESPACE, { token: who.token, games: GAMES });
    const client: Client = { seat: -1, socket, views: [], events: [], errors: [] };
    const problems: unknown[] = [];
    const checked = (read: () => void) => {
      try {
        read();
      } catch (error) {
        problems.push(error);
      }
    };
    socket.on(MatchServerEvent.VIEW, (payload: unknown) => {
      checked(() => {
        const view = MatchViewPayloadSchema.parse(payload);
        expect(payload).toEqual(view);
        if (view.gameType !== 'TARNEEB') throw new Error('Not a Tarneeb view');
        client.views.push(view);
        onView?.(client);
      });
    });
    socket.on(MatchServerEvent.EVENT, (payload: unknown) => {
      checked(() => {
        const { event } = MatchEventPayloadSchema.parse(payload);
        const parsed = TarneebEventSchema.parse(event);
        expect(event).toEqual(parsed);
        client.events.push(parsed);
      });
    });
    socket.on(MatchServerEvent.ERROR, (payload: unknown) => {
      client.errors.push(MatchErrorPayloadSchema.parse(payload));
    });
    const ack = await join(socket, matchId);
    if (!ack.ok) throw new Error(`Could not join: ${ack.error.code}`);
    client.seat = ack.seat;
    await waitFor(() => client.views.length > 0 || problems.length > 0);
    return Object.assign(client, { problems });
  }

  async function fullTable() {
    const players = [await player(), await player(), await player(), await player()];
    const { matchId, roomId } = await liveMatch(players);
    const clients = await Promise.all(players.map((who) => sit(who, matchId)));
    return { players, clients, matchId, roomId };
  }

  async function versionOf(matchId: string): Promise<number> {
    const snapshot = await db.prisma.gameSnapshot.findUnique({ where: { matchId } });
    return snapshot?.version ?? -1;
  }

  /** Sends a move and gives back its refusal. */
  async function refusalOf(client: Client, matchId: string, action: unknown) {
    const seen = client.errors.length;
    client.socket.emit(MatchClientEvent.ACTION, { matchId, action, clientSeq: seen });
    await waitFor(() => client.errors.length > seen);
    const { code, reason, clientSeq } = at(client.errors, seen);
    expect(clientSeq).toBe(seen);
    return reason ?? code;
  }

  it('deals four hands, each to its own seat only, and keeps the deck secret', async () => {
    const { clients, matchId } = await fullTable();

    expect(clients.map((client) => client.seat)).toEqual([0, 1, 2, 3]);
    const hands = clients.map((client) => last(client).view.round.hand);
    expect(hands.map((hand) => hand.length)).toEqual([13, 13, 13, 13]);
    expect(new Set(hands.flat()).size).toBe(52);
    const dealt = await db.prisma.round.findUniqueOrThrow({
      where: { matchId_number: { matchId, number: 1 } },
    });
    expect(dealt).toMatchObject({ revealedDeck: null, revealedSalt: null });
    for (const client of clients) {
      expect(last(client).view.commitment).toBe(dealt.commitment);
      expect(client.problems).toEqual([]);
    }
    expectNoHandLeaked(clients);
  });

  it('refuses moves out of turn, illegal bids and moves of another game; plays legal ones', async () => {
    const { clients, matchId } = await fullTable();
    const turn = last(at(clients, 0)).view.round.turn ?? 0;
    const [first, second] = [at(clients, turn), at(clients, (turn + 1) % 4)];
    const bid = (tricks: number, trump: string) => ({ type: 'BID', tricks, trump });

    expect(await refusalOf(second, matchId, { type: 'PASS' })).toBe('NOT_YOUR_TURN');
    expect(await refusalOf(first, matchId, bid(6, 'spades'))).toBe('BID_TOO_LOW');
    const card = at(last(first).view.round.hand, 0);
    expect(await refusalOf(first, matchId, { type: 'PLAY_CARD', card })).toBe('WRONG_PHASE');
    for (const foreign of [
      { type: 'CALL', tricks: 7, trump: 'spades' },
      { type: 'DASH_CALL' },
      { type: 'ESTIMATE', tricks: 3 },
      bid(7, 'sans'),
    ]) {
      expect(await refusalOf(first, matchId, foreign)).toBe('VALIDATION_ERROR');
    }
    expect(await versionOf(matchId)).toBe(0);

    first.socket.emit(MatchClientEvent.ACTION, {
      matchId,
      action: bid(7, 'hearts'),
      clientSeq: 90,
    });
    await waitFor(() => clients.every((client) => last(client).version === 1));
    expect(await refusalOf(second, matchId, bid(7, 'clubs'))).toBe('BID_NOT_HIGHER');
    expect(last(second).view.round.highestBid).toEqual({
      seat: first.seat,
      tricks: 7,
      trump: 'hearts',
    });
    // A refusal goes to the player who made it, nobody else.
    expect(at(clients, (turn + 2) % 4).errors).toEqual([]);
    clients.forEach((client) => {
      expect(client.problems).toEqual([]);
    });
    expectNoHandLeaked(clients);
  });

  it('timeout, bot takeover, reconnect and a restart: every seat still sees its own hand only', async () => {
    timing.turnTimeoutMs = 30;
    const { players, clients, matchId, roomId } = await fullTable();
    const watcher = at(clients, 0);
    const autoPlayed = (reason: string, seat?: number) =>
      watcher.events.some(
        (event) =>
          event.type === 'AUTO_PLAYED' &&
          event.reason === reason &&
          (seat === undefined || event.seat === seat),
      );
    await waitFor(() => autoPlayed('TIMEOUT'));

    // Seat 2, the watcher's partner, drops: a bot plays for them and nobody sees their hand.
    at(clients, 2).socket.disconnect();
    await waitFor(() => autoPlayed('AWAY', 2));
    const back = await sit(at(players, 2), matchId);
    expect(back.seat).toBe(2);
    expect(last(back).version).toBeGreaterThan(0);

    const everyone: (Client & { problems: unknown[] })[] = [...clients, back];
    for (const client of everyone) client.socket.disconnect();
    await app.close();
    const saved = await versionOf(matchId);
    await boot();
    expect(app.get(MatchService).matchOfRoom(roomId)).toBe(matchId);
    const after = await Promise.all(players.map((who) => sit(who, matchId)));
    expect(after.map((client) => client.seat)).toEqual([0, 1, 2, 3]);
    const resumed = last(at(after, 0)).version;
    expect(resumed).toBeGreaterThanOrEqual(saved);
    await waitFor(() => after.every((client) => last(client).version > resumed));

    everyone.push(...after);
    everyone.forEach((client) => {
      expect(client.problems).toEqual([]);
    });
    expectNoHandLeaked(everyone);
  });

  it('tells an app that does not know Tarneeb to update, and sends it nothing of the match', async () => {
    const ali = await player();
    const { matchId } = await liveMatch([ali, null, null, null]);
    // Every app installed before LAM-74 connects like this: a token and nothing else.
    const old = await open(MATCH_NAMESPACE, { token: ali.token });
    const heard: string[] = [];
    old.onAny((event: string) => heard.push(event));

    await expect(join(old, matchId)).resolves.toMatchObject({
      ok: false,
      error: { code: 'APP_UPDATE_REQUIRED' },
    });
    await new Promise((resolve) => setTimeout(resolve, 150));
    expect(heard).toEqual([]);
  });

  // Nothing here is written by hand: the room, the match and its history all come from the API.
  it('plays a match to 31 from the lobby to the history: two partners against two bots', async () => {
    const [ali, nour] = [await player(), await player()];
    const as = (who: Player) => ({
      Authorization: bearer(who),
      [SUPPORTED_GAMES_HEADER]: GAMES.join(','),
    });
    const created = await http()
      .post('/rooms')
      .set(as(ali))
      .send({ gameType: 'TARNEEB' })
      .expect(201);
    const { id: roomId, code } = CreateRoomResultSchema.parse(created.body);
    await http().post('/rooms/join').set(as(nour)).send({ code }).expect(200);
    const [host, guest] = [
      await open(ROOMS_NAMESPACE, { token: ali.token, games: GAMES }),
      await open(ROOMS_NAMESPACE, { token: nour.token, games: GAMES }),
    ];
    const act = async (socket: ClientSocket, event: string, payload: unknown = {}) => {
      const ack = RoomAckSchema.parse(await socket.emitWithAck(event, payload));
      if (!ack.ok) throw new Error(`${event}: ${ack.error.code}`);
    };
    await act(host, RoomClientEvent.JOIN, { roomId });
    await act(guest, RoomClientEvent.JOIN, { roomId });
    // TARNEEB_RULES §1 — partners sit opposite each other.
    await act(guest, RoomClientEvent.SIT, { seat: 2 });
    await act(guest, RoomClientEvent.READY, { ready: true });
    const starting = new Promise<unknown>((resolve) => {
      host.once(RoomServerEvent.MATCH_STARTING, resolve);
    });
    await act(host, RoomClientEvent.START);
    const { matchId } = MatchStartingPayloadSchema.parse(await starting);
    await waitFor(() => app.get(MatchService).matchOfRoom(roomId) === matchId);

    // They bid in the first round and then leave the bidding to the bots, playing by the rules.
    const play = (client: Client) => {
      const { seat, legal, view } = last(client);
      const move =
        (view.roundNumber === 1 ? legal.find((action) => action.type === 'BID') : undefined) ??
        legal.find((action) => action.type === 'PASS') ??
        legal.at(0);
      if (view.round.turn === seat && move !== undefined) {
        client.socket.emit(MatchClientEvent.ACTION, { matchId, action: move, clientSeq: 1 });
      }
    };
    const clients = [await sit(ali, matchId, play), await sit(nour, matchId, play)];
    expect(clients.map((client) => client.seat)).toEqual([0, 2]);
    await waitFor(
      async () =>
        (await db.prisma.match.findUniqueOrThrow({ where: { id: matchId } })).endedAt !== null,
      90_000,
    );
    await waitFor(() => clients.every((client) => last(client).view.status === 'ENDED'));
    for (const client of clients) {
      expect(client.problems).toEqual([]);
      // Both really played: no turn ran out and no bot moved for them.
      expect(client.events.some((event) => event.type === 'AUTO_PLAYED')).toBe(false);
    }
    expectNoHandLeaked(clients);

    const res = await http().get(`/matches/${matchId}`).set(as(ali)).expect(200);
    const detail = MatchDetailSchema.parse(res.body);
    expect(res.body).toEqual(detail);
    if (detail.gameType !== 'TARNEEB') throw new Error('Not a Tarneeb match');
    expect(detail.rules).toEqual(DEFAULT_TARNEEB_RULES);

    // §7 — partners share a total and a place, and the winners reached the target.
    const standing = (seat: number) => detail.standings?.find((row) => row.seat === seat);
    expect(standing(0)?.total).toBe(standing(2)?.total);
    expect(standing(1)?.total).toBe(standing(3)?.total);
    expect((detail.standings ?? []).map((row) => row.place)).toEqual([1, 1, 3, 3]);
    expect(at(detail.standings ?? [], 0).total).toBeGreaterThanOrEqual(31);
    // The rounds add up to the totals the players saw, team by team, and every deal checks out.
    const sum = (team: 0 | 1) =>
      detail.rounds.reduce((total, round) => total + (round.scores?.at(team) ?? NaN), 0);
    expect([sum(0), sum(1)]).toEqual([standing(0)?.total, standing(1)?.total]);
    expect(last(at(clients, 0)).view.totals).toEqual([sum(0), sum(1)]);
    for (const round of detail.rounds) {
      expect((round.tricks?.[0] ?? 0) + (round.tricks?.[1] ?? 0)).toBe(13);
      expect(round.call?.contract.tricks).toBeGreaterThanOrEqual(7);
      expect(verifyDeck(round.deckOrder ?? [], round.salt ?? '', round.commitment)).toBe(true);
    }

    const list = await http().get('/matches?mine=1').set(as(nour)).expect(200);
    expect(MatchHistoryPageSchema.parse(list.body).items).toEqual([
      expect.objectContaining({
        id: matchId,
        gameType: 'TARNEEB',
        mySeat: 2,
        myPlace: standing(2)?.place,
        standings: detail.standings,
      }),
    ]);
    // An older app still lists the match, but is told to update when it opens it.
    const plain = { Authorization: bearer(ali) };
    const oldList = await http().get('/matches?mine=1').set(plain).expect(200);
    expect(MatchHistoryPageSchema.parse(oldList.body).items).toHaveLength(1);
    const refused = await http().get(`/matches/${matchId}`).set(plain).expect(409);
    expect(refused.body).toMatchObject({ error: { code: 'APP_UPDATE_REQUIRED' } });
    // The table is free for a rematch.
    await expect(
      db.prisma.room.findUniqueOrThrow({ where: { id: roomId } }),
    ).resolves.toMatchObject({ status: RoomStatus.LOBBY, gameType: 'TARNEEB' });
  }, 120_000);
});
