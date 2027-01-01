import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';

import { verifyDeck } from '@lamma/engine';
import {
  CreateRoomResultSchema,
  DEFAULT_TRIX_RULES,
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
  TrixEventSchema,
  type MatchAck,
  type MatchErrorPayload,
  type MatchViewPayload,
  type TrixEvent,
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

type TrixView = Extract<MatchViewPayload, { gameType: 'TRIX' }>;

interface Player {
  id: string;
  token: string;
}

interface Client {
  seat: number;
  socket: ClientSocket;
  views: TrixView[];
  events: TrixEvent[];
  errors: MatchErrorPayload[];
}

/** An app that has a Trix table (LAM-95). */
const GAMES = ['ESTIMATION', 'TARNEEB', 'TRIX'];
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

const last = (client: Client): TrixView => at(client.views, -1);

/**
 * Fairness: every message these clients got, checked for what a seat must not know. `connect` has
 * already compared each message with a strict schema, so a hidden field (another hand, the live
 * deck) can't sit in one unnoticed; this checks that the cards they do hold are their own.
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
    // No card was ever in the hand of two seats: nobody was shown a rival's.
    const cards = [...deal.values()].flatMap((hand) => [...hand]);
    expect(new Set(cards).size).toBe(cards.length);
    for (const hand of deal.values()) expect(hand.size).toBeLessThanOrEqual(13);
  }
}

describe('Trix over the realtime API (integration, LAM-95)', () => {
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

  /** A Trix room in play with these seats (null for a bot) and its live match. */
  async function liveMatch(seats: (Player | null)[]) {
    const host = seats.find((seat) => seat !== null) ?? (await player());
    const room = await createRoom(db.prisma, host.id, {
      status: RoomStatus.PLAYING,
      gameType: 'TRIX',
      ruleConfig: DEFAULT_TRIX_RULES,
    });
    for (const [seat, who] of seats.entries()) {
      if (who === null) await createBotSeat(db.prisma, room.id, seat);
      else await createHumanSeat(db.prisma, room.id, seat, who.id, { ready: true });
    }
    const match = await createMatch(db.prisma, room.id, { gameType: 'TRIX' });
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
        if (view.gameType !== 'TRIX') throw new Error('Not a Trix view');
        client.views.push(view);
        onView?.(client);
      });
    });
    socket.on(MatchServerEvent.EVENT, (payload: unknown) => {
      checked(() => {
        const { event } = MatchEventPayloadSchema.parse(payload);
        const parsed = TrixEventSchema.parse(event);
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

  it('deals four hands, each to its own seat only, and the 7♥ names the first king', async () => {
    const { clients, matchId } = await fullTable();

    expect(clients.map((client) => client.seat)).toEqual([0, 1, 2, 3]);
    const hands = clients.map((client) => last(client).view.round.hand);
    expect(hands.map((hand) => hand.length)).toEqual([13, 13, 13, 13]);
    expect(new Set(hands.flat()).size).toBe(52);
    const king = last(at(clients, 0)).view.round.king;
    // TRIX_RULES §3.2 — the 7♥ is card 31.
    expect(at(hands, king)).toContain(31);
    const dealt = await db.prisma.round.findUniqueOrThrow({
      where: { matchId_number: { matchId, number: 1 } },
    });
    expect(dealt).toMatchObject({ revealedDeck: null, revealedSalt: null });
    for (const client of clients) {
      expect(last(client).view.commitment).toBe(dealt.commitment);
      expect(last(client).view.round).toMatchObject({ phase: 'CHOOSING', turn: king });
      expect(client.problems).toEqual([]);
    }
    expectNoHandLeaked(clients);
  });

  it('refuses moves out of turn, in the wrong phase and of another game; plays legal ones', async () => {
    const { clients, matchId } = await fullTable();
    const king = last(at(clients, 0)).view.round.king;
    const [first, second] = [at(clients, king), at(clients, (king + 1) % 4)];
    const choose = (contract: string) => ({ type: 'CHOOSE_CONTRACT', contract });

    expect(await refusalOf(second, matchId, choose('KING'))).toBe('NOT_YOUR_TURN');
    const card = at(last(first).view.round.hand, 0);
    expect(await refusalOf(first, matchId, { type: 'PLAY_CARD', card })).toBe('WRONG_PHASE');
    expect(await refusalOf(first, matchId, { type: 'DOUBLE', cards: [] })).toBe('WRONG_PHASE');
    for (const foreign of [
      { type: 'BID', tricks: 7, trump: 'spades' },
      { type: 'ESTIMATE', tricks: 3 },
      choose('SANS'),
    ]) {
      expect(await refusalOf(first, matchId, foreign)).toBe('VALIDATION_ERROR');
    }
    expect(await versionOf(matchId)).toBe(0);

    first.socket.emit(MatchClientEvent.ACTION, { matchId, action: choose('KING'), clientSeq: 90 });
    await waitFor(() => clients.every((client) => last(client).version === 1));
    expect(last(second).view.round).toMatchObject({
      contract: 'KING',
      phase: 'DOUBLING',
      turn: king,
    });
    // §6 — the king answers the doubling first, with the K♥ only if they hold it.
    const kingsHand = last(first).view.round.hand;
    expect(last(first).legal).toEqual(
      kingsHand.includes(37)
        ? [
            { type: 'DOUBLE', cards: [] },
            { type: 'DOUBLE', cards: [37] },
          ]
        : [{ type: 'DOUBLE', cards: [] }],
    );
    expect(at(clients, (king + 2) % 4).errors).toEqual([]);
    clients.forEach((client) => {
      expect(client.problems).toEqual([]);
    });
    expectNoHandLeaked(clients);
  });

  it('tells an app that does not know Trix to update, and sends it nothing of the match', async () => {
    const ali = await player();
    const { matchId } = await liveMatch([ali, null, null, null]);
    const old = await open(MATCH_NAMESPACE, { token: ali.token, games: ['ESTIMATION', 'TARNEEB'] });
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
  it('plays Trix Complex from the lobby to the history: two players and two bots', async () => {
    const [ali, nour] = [await player(), await player()];
    const as = (who: Player) => ({
      Authorization: bearer(who),
      [SUPPORTED_GAMES_HEADER]: GAMES.join(','),
    });
    const created = await http().post('/rooms').set(as(ali)).send({ gameType: 'TRIX' }).expect(201);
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
    const complex = { ...DEFAULT_TRIX_RULES, complex: true };
    await act(host, RoomClientEvent.SET_RULES, { ruleConfig: complex });
    await act(guest, RoomClientEvent.SIT, { seat: 2 });
    await act(guest, RoomClientEvent.READY, { ready: true });
    const starting = new Promise<unknown>((resolve) => {
      host.once(RoomServerEvent.MATCH_STARTING, resolve);
    });
    await act(host, RoomClientEvent.START);
    const { matchId } = MatchStartingPayloadSchema.parse(await starting);
    await waitFor(() => app.get(MatchService).matchOfRoom(roomId) === matchId);

    // They double whatever they can in the first round, then make the first legal move.
    const play = (client: Client) => {
      const { seat, legal, view } = last(client);
      const move =
        (view.roundNumber === 1
          ? legal.find((action) => action.type === 'DOUBLE' && action.cards.length > 0)
          : undefined) ?? legal.at(0);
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
      expect(client.events.some((event) => event.type === 'AUTO_PLAYED')).toBe(false);
    }
    expectNoHandLeaked(clients);

    const res = await http().get(`/matches/${matchId}`).set(as(ali)).expect(200);
    const detail = MatchDetailSchema.parse(res.body);
    expect(res.body).toEqual(detail);
    if (detail.gameType !== 'TRIX') throw new Error('Not a Trix match');
    expect(detail.rules).toEqual(complex);

    // §7 — four kingdoms of two games each: Complex and Trix, every seat king once.
    expect(detail.rounds).toHaveLength(8);
    const kings = detail.rounds.map((round) => round.call?.king);
    expect(new Set(kings).size).toBe(4);
    for (let kingdom = 0; kingdom < 4; kingdom++) {
      const games = detail.rounds.slice(kingdom * 2, kingdom * 2 + 2);
      expect(new Set(games.map((round) => round.call?.king)).size).toBe(1);
      expect(games.map((round) => round.call?.contract).sort()).toEqual(['COMPLEX', 'TRIX']);
    }
    // The rounds add up to the totals the players saw, and every deal checks out.
    const sum = (seat: number) =>
      detail.rounds.reduce((total, round) => total + (round.scores?.at(seat) ?? NaN), 0);
    expect(last(at(clients, 0)).view.totals).toEqual([sum(0), sum(1), sum(2), sum(3)]);
    const standing = (seat: number) => detail.standings?.find((row) => row.seat === seat);
    for (const seat of [0, 1, 2, 3]) expect(standing(seat)?.total).toBe(sum(seat));
    for (const round of detail.rounds) {
      expect(verifyDeck(round.deckOrder ?? [], round.salt ?? '', round.commitment)).toBe(true);
      if (round.call?.contract === 'TRIX') {
        expect([...(round.scores ?? [])].sort((a, b) => a - b)).toEqual([50, 100, 150, 200]);
      }
    }

    const list = await http().get('/matches?mine=1').set(as(nour)).expect(200);
    expect(MatchHistoryPageSchema.parse(list.body).items).toEqual([
      expect.objectContaining({ id: matchId, gameType: 'TRIX', mySeat: 2 }),
    ]);
    await expect(
      db.prisma.room.findUniqueOrThrow({ where: { id: roomId } }),
    ).resolves.toMatchObject({ status: RoomStatus.LOBBY, gameType: 'TRIX' });
  }, 120_000);
});
