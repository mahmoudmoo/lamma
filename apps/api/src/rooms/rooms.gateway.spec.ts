import { ConflictException, HttpException, Logger } from '@nestjs/common';

import { DEFAULT_ROOM_RULES, ErrorCode, type LobbyState } from '@lamma/shared';

import { LobbyLimiter } from './lobby.limiter';
import { RoomsGateway, ackErrorOf } from './rooms.gateway';

import type { RoomsEvents } from './rooms.events';
import type { RoomsService } from './rooms.service';
import type { Namespace, Socket } from 'socket.io';

const ME = '11111111-1111-4111-8111-111111111111';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const STATE = { id: ROOM } as LobbyState;

function setup(userId: string | null = ME, limiter = new LobbyLimiter()) {
  const service = {
    get: jest.fn().mockResolvedValue(STATE),
    invite: jest.fn().mockResolvedValue(undefined),
    respondToInvite: jest.fn().mockResolvedValue(STATE),
    sit: jest.fn().mockResolvedValue(STATE),
    addBot: jest.fn().mockResolvedValue(STATE),
    removeBot: jest.fn().mockResolvedValue(STATE),
    kick: jest.fn().mockResolvedValue(STATE),
    setReady: jest.fn().mockResolvedValue(STATE),
    leave: jest.fn().mockResolvedValue(undefined),
    start: jest.fn().mockResolvedValue(STATE),
    rematch: jest.fn().mockResolvedValue(STATE),
    setRules: jest.fn().mockResolvedValue(STATE),
  };
  const events = { attach: jest.fn(), subscribe: jest.fn().mockResolvedValue(undefined) };
  const socket = {
    data: { userId: userId ?? undefined },
    // An app installed before LAM-74: it does not say which games it can show.
    handshake: { auth: { token: 'a.b.c' } as Record<string, unknown> },
    join: jest.fn().mockResolvedValue(undefined),
  };
  const gateway = new RoomsGateway(
    service as unknown as RoomsService,
    events as unknown as RoomsEvents,
    limiter,
  );
  return { service, events, socket, asSocket: socket as unknown as Socket, gateway };
}

describe('RoomsGateway', () => {
  it('hands its namespace to RoomsEvents', () => {
    const { gateway, events } = setup();
    const server = Object.create(null) as Namespace;

    gateway.afterInit(server);

    expect(events.attach).toHaveBeenCalledWith(server);
  });

  it("puts each connection in its player's own channel", async () => {
    const { gateway, socket, asSocket } = setup();
    await gateway.handleConnection(asSocket);
    expect(socket.join).toHaveBeenCalledWith(`user:${ME}`);

    const anonymous = setup(null);
    await anonymous.gateway.handleConnection(anonymous.asSocket);
    expect(anonymous.socket.join).not.toHaveBeenCalled();
  });

  it('room:join checks membership before subscribing the socket', async () => {
    const { gateway, service, events, asSocket } = setup();

    await expect(gateway.join(asSocket, { roomId: ROOM })).resolves.toEqual({
      ok: true,
      state: STATE,
    });
    expect(service.get).toHaveBeenCalledWith(ME, ROOM, ['ESTIMATION']);
    expect(events.subscribe).toHaveBeenCalledWith(asSocket, ROOM);
    expect(service.get.mock.invocationCallOrder[0]).toBeLessThan(
      events.subscribe.mock.invocationCallOrder[0] ?? 0,
    );
  });

  it('tells the service which games the app declared (LAM-74)', async () => {
    const { gateway, service, socket, asSocket } = setup();
    socket.handshake.auth.games = ['ESTIMATION', 'TARNEEB'];

    await gateway.join(asSocket, { roomId: ROOM });
    await gateway.respond(asSocket, { roomId: ROOM, accept: true });

    const games = ['ESTIMATION', 'TARNEEB'];
    expect(service.get).toHaveBeenCalledWith(ME, ROOM, games);
    expect(service.respondToInvite).toHaveBeenCalledWith(ME, ROOM, true, games);
  });

  it('a failed membership check subscribes nothing', async () => {
    const { gateway, service, events, asSocket } = setup();
    service.get.mockRejectedValue(
      new HttpException({ code: ErrorCode.NOT_FOUND, message: 'Room not found' }, 404),
    );

    await expect(gateway.join(asSocket, { roomId: ROOM })).resolves.toEqual({
      ok: false,
      error: { code: 'NOT_FOUND', message: 'Room not found' },
    });
    expect(events.subscribe).not.toHaveBeenCalled();
  });

  it('routes every lobby event to the service as the socket’s player', async () => {
    const { gateway, service, asSocket } = setup();

    await expect(gateway.invite(asSocket, { userIds: [ROOM] })).resolves.toEqual({ ok: true });
    await gateway.sit(asSocket, { seat: 2 });
    await gateway.addBot(asSocket, { seat: 3 });
    await gateway.removeBot(asSocket, { seat: 3 });
    await gateway.kick(asSocket, { userId: ROOM });
    await gateway.ready(asSocket, { ready: true });
    await expect(gateway.start(asSocket, undefined)).resolves.toEqual({ ok: true, state: STATE });
    await expect(gateway.rematch(asSocket, undefined)).resolves.toEqual({ ok: true, state: STATE });
    await expect(
      gateway.setRules(asSocket, { ruleConfig: { ...DEFAULT_ROOM_RULES, rounds: 9 } }),
    ).resolves.toEqual({ ok: true, state: STATE });
    await expect(gateway.leave(asSocket, undefined)).resolves.toEqual({ ok: true });

    expect(service.invite).toHaveBeenCalledWith(ME, [ROOM]);
    expect(service.sit).toHaveBeenCalledWith(ME, 2);
    expect(service.addBot).toHaveBeenCalledWith(ME, 3, 'NORMAL');
    expect(service.removeBot).toHaveBeenCalledWith(ME, 3);
    expect(service.kick).toHaveBeenCalledWith(ME, ROOM);
    expect(service.setReady).toHaveBeenCalledWith(ME, true);
    expect(service.start).toHaveBeenCalledWith(ME);
    expect(service.rematch).toHaveBeenCalledWith(ME);
    expect(service.setRules).toHaveBeenCalledWith(ME, { ...DEFAULT_ROOM_RULES, rounds: 9 });
    expect(service.leave).toHaveBeenCalledWith(ME);
  });

  it('room:setRules leaves the rules to the room’s game, but they must be an object', async () => {
    const { gateway, service, asSocket } = setup();
    await gateway.setRules(asSocket, { ruleConfig: { target: 41 } });
    expect(service.setRules).toHaveBeenCalledWith(ME, { target: 41 });

    for (const payload of [undefined, {}, { ruleConfig: null }, { ruleConfig: [1] }]) {
      await expect(gateway.setRules(asSocket, payload)).resolves.toMatchObject({
        ok: false,
        error: { code: 'VALIDATION_ERROR' },
      });
    }
    expect(service.setRules).toHaveBeenCalledTimes(1);
  });

  it('accepting an invite subscribes the socket; declining does not', async () => {
    const { gateway, service, events, asSocket } = setup();

    await expect(gateway.respond(asSocket, { roomId: ROOM, accept: true })).resolves.toEqual({
      ok: true,
      state: STATE,
    });
    expect(events.subscribe).toHaveBeenCalledWith(asSocket, ROOM);

    service.respondToInvite.mockResolvedValue(null);
    events.subscribe.mockClear();
    await expect(gateway.respond(asSocket, { roomId: ROOM, accept: false })).resolves.toEqual({
      ok: true,
    });
    expect(events.subscribe).not.toHaveBeenCalled();
  });

  it('rejects a malformed payload without calling the service', async () => {
    const { gateway, service, asSocket } = setup();

    const ack = await gateway.sit(asSocket, { seat: 9 });

    expect(ack).toMatchObject({ ok: false, error: { code: 'VALIDATION_ERROR' } });
    expect(service.sit).not.toHaveBeenCalled();
  });

  it('answers UNAUTHORIZED for a socket without a player', async () => {
    const { gateway, asSocket } = setup(null);
    await expect(gateway.sit(asSocket, { seat: 1 })).resolves.toMatchObject({
      ok: false,
      error: { code: 'UNAUTHORIZED' },
    });
  });

  it('masks unexpected errors and logs them', async () => {
    const { gateway, service, asSocket } = setup();
    const log = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    service.start.mockRejectedValue(new Error('db down'));

    await expect(gateway.start(asSocket, {})).resolves.toEqual({
      ok: false,
      error: { code: 'INTERNAL_ERROR', message: 'Something went wrong' },
    });
    expect(log).toHaveBeenCalled();
    log.mockRestore();
  });
});

describe('ackErrorOf', () => {
  it('keeps the code and message of an API error', () => {
    expect(ackErrorOf(new ConflictException({ code: 'ROOM_FULL', message: 'Full' }))).toEqual({
      code: 'ROOM_FULL',
      message: 'Full',
    });
  });

  it('falls back to BAD_REQUEST for an HTTP error without a code', () => {
    expect(ackErrorOf(new ConflictException('plain'))).toEqual({
      code: 'BAD_REQUEST',
      message: 'plain',
    });
    expect(ackErrorOf(new HttpException('text body', 400))).toEqual({
      code: 'BAD_REQUEST',
      message: 'text body',
    });
  });

  it('is null for anything else', () => {
    expect(ackErrorOf(new Error('x'))).toBeNull();
  });

  describe('lobby rate limit (LAM-67)', () => {
    it('refuses the 21st lobby event within 10 s without reaching the service', async () => {
      const now = jest.fn(() => 1_000);
      const { gateway, service, asSocket } = setup(ME, new LobbyLimiter(now));

      for (let i = 0; i < 20; i += 1) {
        await expect(gateway.sit(asSocket, { seat: 1 })).resolves.toMatchObject({ ok: true });
      }
      await expect(gateway.invite(asSocket, { userIds: [ROOM] })).resolves.toEqual({
        ok: false,
        error: { code: ErrorCode.RATE_LIMITED, message: expect.any(String) as string },
      });
      expect(service.sit).toHaveBeenCalledTimes(20);
      expect(service.invite).not.toHaveBeenCalled();

      now.mockReturnValue(11_001);
      await expect(gateway.invite(asSocket, { userIds: [ROOM] })).resolves.toEqual({ ok: true });
    });

    it('counts the budget per player, not per connection', async () => {
      const limiter = new LobbyLimiter(() => 1_000);
      const first = setup(ME, limiter);
      const second = setup(ME, limiter);
      const other = setup('22222222-2222-4222-8222-222222222222', limiter);

      for (let i = 0; i < 20; i += 1) {
        await first.gateway.ready(first.asSocket, { ready: true });
      }
      await expect(second.gateway.ready(second.asSocket, { ready: true })).resolves.toMatchObject({
        ok: false,
        error: { code: ErrorCode.RATE_LIMITED },
      });
      await expect(other.gateway.ready(other.asSocket, { ready: true })).resolves.toMatchObject({
        ok: true,
      });
    });

    it('does not spend the budget on a malformed payload or an anonymous socket', async () => {
      const limiter = new LobbyLimiter(() => 1_000);
      const { gateway, asSocket } = setup(ME, limiter);
      for (let i = 0; i < 25; i += 1) {
        await gateway.sit(asSocket, { seat: 9 });
      }
      await expect(gateway.sit(asSocket, { seat: 1 })).resolves.toMatchObject({ ok: true });
      expect(limiter.trackedKeys).toBe(1);
    });
  });
});
