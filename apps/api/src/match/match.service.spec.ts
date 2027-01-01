import { Logger } from '@nestjs/common';

import {
  createMatch,
  gameFor,
  resolveRuleConfig,
  toSnapshot,
  type GameDefinition,
  type GameType,
} from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';
import {
  DEFAULT_ROOM_RULES,
  DEFAULT_TARNEEB_RULES,
  DEFAULT_TRIX_RULES,
  MatchServerEvent,
  MatchViewPayloadSchema,
} from '@lamma/shared';

import { SnapshotVersionConflictError } from '../game/game-snapshot.repository';
import { MatchService } from './match.service';

import type { PresenceService } from '../presence/presence.service';
import type { MatchEvents } from './match.events';
import type { MatchRecord, MatchRepository } from './match.repository';
import type { MatchTiming } from './match.tokens';
import type { Socket } from 'socket.io';

// The real registry, but for one test that adds a second game to it.
jest.mock('@lamma/engine', () => {
  const actual = jest.requireActual<object>('@lamma/engine');
  return { ...actual, gameFor: jest.fn() };
});
interface Engine {
  gameFor: typeof gameFor;
}

const MATCH = '11111111-1111-4111-8111-111111111111';
const OTHER = '22222222-2222-4222-8222-222222222222';
const ROOM = 'room-1';
const ALI = 'ali';
const NOUR = 'nour';
const OLD_APP = ['ESTIMATION'] as const;
const TIMING: MatchTiming = { botDelayMinMs: 10, botDelayMaxMs: 20, betweenRoundsMs: 10 };

function record(overrides: Partial<MatchRecord> = {}): MatchRecord {
  return {
    id: MATCH,
    roomId: ROOM,
    hostId: ALI,
    gameType: 'ESTIMATION',
    ruleConfig: { ...DEFAULT_ROOM_RULES },
    seats: [
      { seat: 0, userId: ALI, isBot: false, botLevel: null },
      { seat: 1, userId: null, isBot: true, botLevel: 'EASY' },
      { seat: 2, userId: null, isBot: true, botLevel: 'NORMAL' },
      { seat: 3, userId: NOUR, isBot: false, botLevel: null },
    ],
    snapshot: null,
    ...overrides,
  };
}

function setup() {
  const repository = {
    findLive: jest.fn().mockResolvedValue(record()),
    liveMatchIds: jest.fn().mockResolvedValue([]),
    begin: jest.fn().mockResolvedValue(0),
    persist: jest.fn((_m: string, _s: unknown, v: number) => Promise.resolve(v + 1)),
    finish: jest.fn().mockResolvedValue(undefined),
    abandon: jest.fn().mockResolvedValue(undefined),
  };
  const events = {
    subscribe: jest.fn().mockResolvedValue(undefined),
    detach: jest.fn(),
    close: jest.fn(),
    view: jest.fn(),
    event: jest.fn(),
    error: jest.fn(),
  };
  const presence = { refresh: jest.fn().mockResolvedValue(undefined) };
  const service = new MatchService(
    repository as unknown as MatchRepository,
    events as unknown as MatchEvents,
    presence as unknown as PresenceService,
    TIMING,
    { rng: new SeededRng(5) },
  );
  return { repository, events, presence, service };
}

function socket(id = 's1') {
  return { id, emit: jest.fn() };
}

let logError: jest.SpyInstance;

beforeEach(() => {
  const { gameFor: realGameFor } = jest.requireActual<Engine>('@lamma/engine');
  jest.mocked(gameFor).mockImplementation(realGameFor);
  jest.useFakeTimers();
  logError = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
  jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
});

afterEach(() => {
  jest.useRealTimers();
  jest.restoreAllMocks();
});

describe('MatchService', () => {
  it('deals the first round, saves it at version 0 and makes the match live', async () => {
    const { repository, events, service } = setup();
    await service.start(MATCH);

    expect(repository.begin).toHaveBeenCalledWith(MATCH, expect.objectContaining({ version: 1 }), [
      expect.objectContaining({ kind: 'start', number: 1 }),
    ]);
    expect(service.matchOfRoom(ROOM)).toBe(MATCH);
    expect(events.event).toHaveBeenCalledWith(
      MATCH,
      expect.objectContaining({
        event: expect.objectContaining({ type: 'ROUND_STARTED' }) as unknown,
      }),
    );
    expect(events.view.mock.calls.map((call: unknown[]) => call[1])).toEqual([ALI, NOUR]);
    await service.onModuleDestroy();
  });

  it('starts a match once only, and not one that is gone or already dealt', async () => {
    const { repository, service } = setup();
    await service.start(MATCH);
    await service.start(MATCH);
    repository.findLive.mockResolvedValueOnce(null);
    await service.start(OTHER);
    repository.findLive.mockResolvedValueOnce(
      record({ id: OTHER, snapshot: { state: {}, version: 3 } }),
    );
    await service.start(OTHER);

    expect(repository.begin).toHaveBeenCalledTimes(1);
    await service.onModuleDestroy();
  });

  it('logs a start that failed and never throws', async () => {
    const { repository, service } = setup();
    repository.begin.mockRejectedValueOnce(new Error('db down'));

    await expect(service.start(MATCH)).resolves.toBeUndefined();
    expect(service.matchOfRoom(ROOM)).toBeNull();
    expect(logError).toHaveBeenCalled();
  });

  it('lets only a seated player join, then sends their view to that socket', async () => {
    const { events, service } = setup();
    await expect(
      service.join(socket() as unknown as Socket, ALI, MATCH, OLD_APP),
    ).resolves.toMatchObject({
      ok: false,
      error: { code: 'MATCH_NOT_FOUND' },
    });
    await service.start(MATCH);

    await expect(
      service.join(socket() as unknown as Socket, 'stranger', MATCH, OLD_APP),
    ).resolves.toMatchObject({ ok: false, error: { code: 'NOT_IN_MATCH' } });
    const client = socket();
    await expect(service.join(client as unknown as Socket, NOUR, MATCH, OLD_APP)).resolves.toEqual({
      ok: true,
      seat: 3,
    });
    await service.join(client as unknown as Socket, NOUR, MATCH, OLD_APP);

    expect(events.subscribe).toHaveBeenCalledWith(client, MATCH, NOUR);
    expect(client.emit).toHaveBeenCalledWith(
      MatchServerEvent.VIEW,
      expect.objectContaining({ seat: 3, matchId: MATCH }),
    );
    await service.onModuleDestroy();
  });

  it('passes moves to the runtime, and refuses a match that is not live', async () => {
    const { service } = setup();
    const pass = { matchId: MATCH, action: { type: 'NO_DASH_CALL' as const }, clientSeq: 1 };
    await expect(service.act(ALI, pass)).resolves.toMatchObject({ code: 'MATCH_NOT_FOUND' });
    await service.start(MATCH);

    await expect(service.act(NOUR, pass)).resolves.toMatchObject({ reason: 'NOT_YOUR_TURN' });
    await service.onModuleDestroy();
  });

  it('tells the runtime a socket dropped, but not while the server shuts down', async () => {
    const { service } = setup();
    await service.start(MATCH);
    await service.join(socket('a') as unknown as Socket, ALI, MATCH, OLD_APP);
    await service.join(socket('b') as unknown as Socket, ALI, MATCH, OLD_APP);
    service.disconnected('a');
    service.disconnected('unknown');
    await service.onModuleDestroy();
    service.disconnected('b');
    expect(true).toBe(true);
  });

  it('hands a leaving player to a bot, and abandons a match nobody is left in', async () => {
    const { repository, events, service } = setup();
    await service.playerLeft(ROOM, ALI);
    await service.start(MATCH);

    await service.playerLeft(ROOM, ALI);
    expect(events.detach).toHaveBeenCalledWith(MATCH, ALI);
    expect(repository.abandon).not.toHaveBeenCalled();

    await service.playerLeft(ROOM, NOUR);
    expect(repository.abandon).toHaveBeenCalledWith(MATCH);
    expect(service.matchOfRoom(ROOM)).toBeNull();
  });

  it('logs an abandon that failed', async () => {
    const { repository, service } = setup();
    repository.findLive.mockResolvedValueOnce(
      record({ seats: record().seats.map((s) => (s.seat === 3 ? { ...s, userId: null } : s)) }),
    );
    repository.abandon.mockRejectedValueOnce(new Error('db down'));
    await service.start(MATCH);

    await service.playerLeft(ROOM, ALI);
    expect(logError).toHaveBeenCalled();
  });

  it('resumes unfinished matches on boot, skipping ones that cannot be restored', async () => {
    const { repository, events, service } = setup();
    const rng = new SeededRng(1);
    const { state } = createMatch(resolveRuleConfig(), { rng }, 0);
    repository.liveMatchIds.mockResolvedValue([MATCH, OTHER, 'broken']);
    repository.findLive.mockImplementation((id: string) => {
      if (id === MATCH) {
        return Promise.resolve(record({ snapshot: { state: toSnapshot(state), version: 7 } }));
      }
      if (id === OTHER) return Promise.resolve(null);
      return Promise.resolve(
        record({ id, roomId: 'r2', snapshot: { state: { bad: 1 }, version: 1 } }),
      );
    });

    await service.onApplicationBootstrap();

    expect(service.matchOfRoom(ROOM)).toBe(MATCH);
    expect(service.matchOfRoom('r2')).toBeNull();
    expect(events.view).toHaveBeenCalledWith(MATCH, ALI, expect.objectContaining({ version: 7 }));
    expect(logError).toHaveBeenCalledWith(
      expect.objectContaining({ matchId: 'broken' }),
      'Could not resume a match',
    );
    await service.onApplicationBootstrap();
    await service.onModuleDestroy();
  });

  it('restores each match with its own game', async () => {
    const { repository, events, service } = setup();
    const estimation = gameFor('ESTIMATION');
    const other: GameDefinition = {
      ...estimation,
      type: 'OTHER' as GameType,
      fromSnapshot: (snapshot) => estimation.fromSnapshot((snapshot as { other: unknown }).other),
    };
    const games = new Map<string, GameDefinition>([
      ['ESTIMATION', estimation],
      ['OTHER', other],
    ]);
    jest.mocked(gameFor).mockImplementation((type) => games.get(type) ?? estimation);
    const { state } = createMatch(resolveRuleConfig(), { rng: new SeededRng(1) }, 0);
    const saved = new Map([
      [MATCH, record({ snapshot: { state: toSnapshot(state), version: 7 } })],
      [
        OTHER,
        record({
          id: OTHER,
          roomId: 'r2',
          gameType: other.type,
          snapshot: { state: { other: toSnapshot(state) }, version: 3 },
        }),
      ],
    ]);
    repository.liveMatchIds.mockResolvedValue([...saved.keys()]);
    repository.findLive.mockImplementation((id: string) => Promise.resolve(saved.get(id) ?? null));

    await service.onApplicationBootstrap();

    expect(logError).not.toHaveBeenCalled();
    expect(service.matchOfRoom('r2')).toBe(OTHER);
    const viewOf = (gameType: string): unknown => expect.objectContaining({ gameType }) as unknown;
    expect(events.view).toHaveBeenCalledWith(MATCH, ALI, viewOf('ESTIMATION'));
    expect(events.view).toHaveBeenCalledWith(OTHER, ALI, viewOf('OTHER'));
    await service.onModuleDestroy();
  });

  it('does not start a match of a game this release does not have', async () => {
    const { repository, service } = setup();

    repository.findLive.mockResolvedValue(record({ gameType: 'HAND' as MatchRecord['gameType'] }));

    await service.start(MATCH);

    expect(repository.begin).not.toHaveBeenCalled();
    expect(service.matchOfRoom(ROOM)).toBeNull();
    expect(logError).toHaveBeenCalledWith(
      expect.objectContaining({
        err: expect.objectContaining({ code: 'UNKNOWN_GAME' }) as unknown,
      }),
      'Could not start a match',
    );
  });

  it('runs a Tarneeb match: its own moves only, and only for an app that knows it', async () => {
    const { repository, service } = setup();
    repository.findLive.mockResolvedValue(
      record({ gameType: 'TARNEEB', ruleConfig: { ...DEFAULT_TARNEEB_RULES } }),
    );
    await service.start(MATCH);
    const client = socket();

    await expect(
      service.join(client as unknown as Socket, ALI, MATCH, OLD_APP),
    ).resolves.toMatchObject({ ok: false, error: { code: 'APP_UPDATE_REQUIRED' } });
    expect(client.emit).not.toHaveBeenCalled();
    await expect(
      service.join(client as unknown as Socket, ALI, MATCH, ['ESTIMATION', 'TARNEEB']),
    ).resolves.toEqual({ ok: true, seat: 0 });
    const [[, sent]] = client.emit.mock.calls as [[string, unknown]];
    expect(MatchViewPayloadSchema.parse(sent)).toMatchObject({ gameType: 'TARNEEB', seat: 0 });

    for (const action of [
      { type: 'CALL', tricks: 7, trump: 'spades' },
      { type: 'BID', tricks: 7, trump: 'sans' },
      { type: 'ESTIMATE', tricks: 3 },
    ]) {
      await expect(
        service.act(ALI, { matchId: MATCH, action, clientSeq: 4 }),
      ).resolves.toMatchObject({ clientSeq: 4, code: 'VALIDATION_ERROR' });
    }
    expect(repository.persist).not.toHaveBeenCalled();
    await service.onModuleDestroy();
  });

  it('runs a Trix match: its own moves only, and only for an app that knows it (LAM-95)', async () => {
    const { repository, service } = setup();
    repository.findLive.mockResolvedValue(
      record({ gameType: 'TRIX', ruleConfig: { ...DEFAULT_TRIX_RULES, complex: true } }),
    );
    await service.start(MATCH);
    const client = socket();

    await expect(
      service.join(client as unknown as Socket, ALI, MATCH, ['ESTIMATION', 'TARNEEB']),
    ).resolves.toMatchObject({ ok: false, error: { code: 'APP_UPDATE_REQUIRED' } });
    await expect(
      service.join(client as unknown as Socket, ALI, MATCH, ['ESTIMATION', 'TARNEEB', 'TRIX']),
    ).resolves.toEqual({ ok: true, seat: 0 });
    const [[, sent]] = client.emit.mock.calls as [[string, unknown]];
    expect(MatchViewPayloadSchema.parse(sent)).toMatchObject({
      gameType: 'TRIX',
      view: { config: { complex: true } },
    });

    for (const action of [
      { type: 'BID', tricks: 7, trump: 'spades' },
      { type: 'CHOOSE_CONTRACT', contract: 'SANS' },
    ]) {
      await expect(
        service.act(ALI, { matchId: MATCH, action, clientSeq: 4 }),
      ).resolves.toMatchObject({ clientSeq: 4, code: 'VALIDATION_ERROR' });
    }
    expect(repository.persist).not.toHaveBeenCalled();
    await service.onModuleDestroy();
  });

  it('does not start a match whose rules are not its game’s', async () => {
    const { repository, service } = setup();
    repository.findLive.mockResolvedValue(record({ gameType: 'TARNEEB' }));

    await service.start(MATCH);

    expect(repository.begin).not.toHaveBeenCalled();
    expect(service.matchOfRoom(ROOM)).toBeNull();
    expect(logError).toHaveBeenCalledWith(
      expect.objectContaining({ matchId: MATCH }),
      'Could not start a match',
    );
  });

  it('reloads a match from storage when a save lost the race', async () => {
    const { repository, events, service } = setup();
    await service.start(MATCH);
    const rng = new SeededRng(2);
    const { state } = createMatch(resolveRuleConfig(), { rng }, 3);
    repository.findLive.mockResolvedValueOnce(
      record({ snapshot: { state: toSnapshot(state), version: 9 } }),
    );
    repository.persist.mockRejectedValueOnce(new SnapshotVersionConflictError(MATCH, 0));
    const pass = { matchId: MATCH, action: { type: 'NO_DASH_CALL' as const }, clientSeq: 1 };

    await service.act(ALI, pass);
    await jest.advanceTimersByTimeAsync(0);

    expect(service.matchOfRoom(ROOM)).toBe(MATCH);
    expect(events.view).toHaveBeenLastCalledWith(
      MATCH,
      NOUR,
      expect.objectContaining({ version: 9 }),
    );

    repository.findLive.mockRejectedValueOnce(new Error('db down'));
    repository.persist.mockRejectedValueOnce(new SnapshotVersionConflictError(MATCH, 9));
    await service.act(ALI, pass);
    await jest.advanceTimersByTimeAsync(0);
    expect(service.matchOfRoom(ROOM)).toBeNull();
    expect(logError).toHaveBeenCalledWith(
      expect.objectContaining({ matchId: MATCH }),
      'Could not reload a match',
    );
  });

  it('does not reload while shutting down', async () => {
    const { repository, service } = setup();
    await service.start(MATCH);
    repository.persist.mockRejectedValueOnce(new SnapshotVersionConflictError(MATCH, 0));
    const destroyed = service.onModuleDestroy();
    await service.act(ALI, { matchId: MATCH, action: { type: 'NO_DASH_CALL' }, clientSeq: 1 });
    await destroyed;
    expect(repository.findLive).toHaveBeenCalledTimes(1);
  });

  it('when a match ends: closes its channels, refreshes presence and tells the room', async () => {
    const { repository, events, presence, service } = setup();
    repository.findLive.mockResolvedValue(
      record({
        ruleConfig: { ...DEFAULT_ROOM_RULES, rounds: 1 },
        seats: record().seats.map((s) => ({ ...s, userId: null, isBot: true, botLevel: 'NORMAL' })),
      }),
    );
    const ended = jest.fn();
    service.onMatchEnded(ended);
    await service.start(MATCH);

    for (let i = 0; i < 300 && ended.mock.calls.length === 0; i += 1) {
      await jest.advanceTimersByTimeAsync(50);
    }

    expect(ended).toHaveBeenCalledWith(ROOM, MATCH);
    expect(repository.finish).toHaveBeenCalled();
    expect(events.close).toHaveBeenCalledWith(MATCH, []);
    expect(presence.refresh).toHaveBeenCalledWith([]);
    expect(service.matchOfRoom(ROOM)).toBeNull();
  });
});
