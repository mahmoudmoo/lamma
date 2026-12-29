import { Logger } from '@nestjs/common';

import { MatchGateway, clientSeqOf } from './match.gateway';
import { MatchLimiter } from './match.limiter';

import type { MatchEvents } from './match.events';
import type { MatchService } from './match.service';
import type { Namespace, Socket } from 'socket.io';

const MATCH = '11111111-1111-4111-8111-111111111111';

function setup(limiter = new MatchLimiter(() => 0)) {
  const matches = {
    join: jest.fn().mockResolvedValue({ ok: true, seat: 2 }),
    act: jest.fn().mockResolvedValue(null),
    disconnected: jest.fn(),
  };
  const events = { attach: jest.fn(), error: jest.fn() };
  const gateway = new MatchGateway(
    matches as unknown as MatchService,
    events as unknown as MatchEvents,
    limiter,
  );
  return { matches, events, gateway };
}

function socket(userId: string | null = 'u1') {
  return {
    id: 's1',
    data: userId === null ? {} : { userId },
    handshake: { auth: { games: ['ESTIMATION', 'TARNEEB'] } },
  } as unknown as Socket;
}

beforeEach(() => {
  jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
});

afterEach(() => {
  jest.restoreAllMocks();
});

describe('clientSeqOf', () => {
  it('reads an integer clientSeq and nothing else', () => {
    expect(clientSeqOf({ clientSeq: 4 })).toBe(4);
    expect(clientSeqOf({ clientSeq: '4' })).toBeNull();
    expect(clientSeqOf({ clientSeq: 1.5 })).toBeNull();
    expect(clientSeqOf(null)).toBeNull();
    expect(clientSeqOf('x')).toBeNull();
  });
});

describe('MatchGateway', () => {
  it('hands its namespace to the events and reports drops', () => {
    const { events, matches, gateway } = setup();
    const server = { name: '/match' } as unknown as Namespace;
    gateway.afterInit(server);
    gateway.handleDisconnect(socket());

    expect(events.attach).toHaveBeenCalledWith(server);
    expect(matches.disconnected).toHaveBeenCalledWith('s1');
  });

  it('joins with the token player only, after validating the payload', async () => {
    const { matches, gateway } = setup();
    const client = socket();

    await expect(gateway.join(client, { matchId: MATCH })).resolves.toEqual({ ok: true, seat: 2 });
    expect(matches.join).toHaveBeenCalledWith(client, 'u1', MATCH, ['ESTIMATION', 'TARNEEB']);
    await expect(gateway.join(client, { matchId: 'nope' })).resolves.toMatchObject({
      ok: false,
      error: { code: 'VALIDATION_ERROR' },
    });
    await expect(gateway.join(socket(null), { matchId: MATCH })).resolves.toMatchObject({
      error: { code: 'UNAUTHORIZED' },
    });
    matches.join.mockRejectedValueOnce(new Error('boom'));
    await expect(gateway.join(client, { matchId: MATCH })).resolves.toMatchObject({
      error: { code: 'INTERNAL_ERROR' },
    });
  });

  it('plays a valid move and answers only a refusal', async () => {
    const { matches, events, gateway } = setup();
    const client = socket();
    const move = { matchId: MATCH, action: { type: 'PASS' }, clientSeq: 3 };

    await gateway.action(client, move);
    expect(matches.act).toHaveBeenCalledWith('u1', move);
    expect(events.error).not.toHaveBeenCalled();

    const refusal = { clientSeq: 3, code: 'ILLEGAL_ACTION', message: 'm' };
    matches.act.mockResolvedValueOnce(refusal);
    await gateway.action(client, move);
    expect(events.error).toHaveBeenLastCalledWith(client, refusal);
  });

  it('answers a bad payload, a missing player and a crash with match:error', async () => {
    const { matches, events, gateway } = setup();
    const client = socket();

    await gateway.action(client, { matchId: MATCH, action: 'DEAL', clientSeq: 9 });
    expect(events.error).toHaveBeenLastCalledWith(
      client,
      expect.objectContaining({ clientSeq: 9, code: 'VALIDATION_ERROR' }),
    );
    await gateway.action(socket(null), { clientSeq: 1 });
    expect(events.error).toHaveBeenLastCalledWith(
      expect.anything(),
      expect.objectContaining({ clientSeq: 1, code: 'UNAUTHORIZED' }),
    );
    matches.act.mockRejectedValueOnce(new Error('boom'));
    await gateway.action(client, { matchId: MATCH, action: { type: 'PASS' }, clientSeq: 2 });
    expect(events.error).toHaveBeenLastCalledWith(
      client,
      expect.objectContaining({ clientSeq: 2, code: 'INTERNAL_ERROR' }),
    );
  });

  it('refuses a sixth move within a second without reaching the match (Standards §10)', async () => {
    let now = 0;
    const { matches, events, gateway } = setup(new MatchLimiter(() => now));
    const client = socket();
    const move = (clientSeq: number) => ({ matchId: MATCH, action: { type: 'PASS' }, clientSeq });

    for (let seq = 0; seq < 5; seq += 1) {
      await gateway.action(client, move(seq));
    }
    expect(matches.act).toHaveBeenCalledTimes(5);
    expect(events.error).not.toHaveBeenCalled();

    await gateway.action(client, move(5));
    expect(matches.act).toHaveBeenCalledTimes(5);
    expect(events.error).toHaveBeenLastCalledWith(
      client,
      expect.objectContaining({ clientSeq: 5, code: 'RATE_LIMITED' }),
    );

    now = 1001;
    await gateway.action(client, move(6));
    expect(matches.act).toHaveBeenCalledTimes(6);
  });

  it('counts the budget per player, not per connection', async () => {
    const { matches, gateway } = setup();
    const first = socket('u1');
    const second = { id: 's2', data: { userId: 'u1' } } as unknown as Socket;
    const other = socket('u2');
    const move = { matchId: MATCH, action: { type: 'PASS' }, clientSeq: 1 };

    for (let i = 0; i < 3; i += 1) await gateway.action(first, move);
    for (let i = 0; i < 3; i += 1) await gateway.action(second, move);
    await gateway.action(other, move);

    expect(matches.act.mock.calls.filter(([userId]) => userId === 'u1')).toHaveLength(5);
    expect(matches.act).toHaveBeenLastCalledWith('u2', move);
  });
});
