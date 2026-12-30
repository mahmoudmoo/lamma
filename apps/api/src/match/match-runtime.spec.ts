import {
  createMatch,
  estimationGame,
  legalMatchActions,
  resolveRuleConfig,
  verifyDeck,
  type MatchEvent,
  type MatchState,
  type Seat,
} from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';
import type { MatchEventPayload, MatchViewPayload } from '@lamma/shared';

import { SnapshotVersionConflictError } from '../game/game-snapshot.repository';
import { MatchRuntime, roundWritesOf, type SeatPlayer } from './match-runtime';

import type { RoundWrite } from './match.repository';
import type { MatchTiming } from './match.tokens';

const MATCH = '11111111-1111-4111-8111-111111111111';
const ROOM = 'room-1';
const ALI = 'ali';
const NOUR = 'nour';
const TIMING: MatchTiming = { botDelayMinMs: 600, botDelayMaxMs: 1200, betweenRoundsMs: 4000 };
const TURN_MS = 30_000;

interface Saved {
  version: number;
  writes: readonly RoundWrite[];
}

function setup(
  options: {
    players?: (string | null)[];
    rounds?: number;
    firstDealer?: Seat;
    timing?: MatchTiming;
    seed?: number;
  } = {},
) {
  const rng = new SeededRng(options.seed ?? 7);
  const randomness = { rng };
  const config = resolveRuleConfig({ rounds: options.rounds ?? 18 });
  const first = createMatch(config, randomness, options.firstDealer ?? 3);
  const players = options.players ?? [ALI, null, null, NOUR];
  const seats: SeatPlayer[] = players.map((userId, seat) => ({
    seat: seat as Seat,
    userId,
    difficulty: 'normal',
  }));
  const saved: Saved[] = [];
  const repository = {
    persist: jest.fn(
      (_id: string, _state: unknown, expected: number, writes: readonly RoundWrite[]) => {
        saved.push({ version: expected + 1, writes });
        return Promise.resolve(expected + 1);
      },
    ),
    finish: jest.fn().mockResolvedValue(undefined),
  };
  const views: { userId: string; payload: MatchViewPayload }[] = [];
  const events: MatchEventPayload[] = [];
  const outbox = {
    view: jest.fn((_m: string, userId: string, payload: MatchViewPayload) => {
      views.push({ userId, payload });
    }),
    event: jest.fn((_m: string, payload: MatchEventPayload) => {
      events.push(payload);
    }),
  };
  const logger = { warn: jest.fn(), error: jest.fn() };
  const onEnded = jest.fn();
  const onConflict = jest.fn();
  const runtime = new MatchRuntime(MATCH, ROOM, estimationGame, seats, first.state, 0, {
    repository,
    outbox,
    timing: options.timing ?? TIMING,
    randomness,
    logger,
    onEnded,
    onConflict,
  });
  const lastView = (userId: string): MatchViewPayload => {
    const found = views.filter((v) => v.userId === userId).at(-1);
    if (found === undefined) throw new Error(`No view for ${userId}`);
    return found.payload;
  };
  const types = () => events.map((e) => e.event.type);
  return {
    runtime,
    first,
    repository,
    views,
    events,
    logger,
    onEnded,
    onConflict,
    saved,
    lastView,
    types,
  };
}

/** Whose turn it is, read from a player's latest view. */
function turnOf(view: MatchViewPayload): Seat | null {
  return view.view.round.turn as Seat | null;
}

beforeEach(() => {
  jest.useFakeTimers();
});

afterEach(() => {
  jest.useRealTimers();
});

describe('MatchRuntime', () => {
  it('sends the first deal: public events to all, each player only their own hand', () => {
    const { runtime, first, views, types } = setup();
    runtime.start(first.events);

    expect(types()).toEqual(['ROUND_STARTED', 'TURN']);
    expect(views.map((v) => v.userId)).toEqual([ALI, NOUR]);
    for (const { payload } of views) {
      expect(payload.view.round.hand).toHaveLength(13);
      expect(payload.view.round).not.toHaveProperty('hands');
      expect(JSON.stringify(payload)).not.toContain(first.state.deal.salt);
      expect(payload.version).toBe(0);
    }
    const aliHand = views[0]?.payload.view.round.hand ?? [];
    const nourHand = views[1]?.payload.view.round.hand ?? [];
    expect(aliHand.filter((card) => nourHand.includes(card))).toEqual([]);
    expect(runtime.players()).toEqual([ALI, NOUR]);
    expect(runtime.seatOf(NOUR)).toBe(3);
    expect(runtime.seatOf('stranger')).toBeNull();
  });

  it('plays a legal move, saves it, then sends it', async () => {
    // Dealer 3: seat 0 (Ali) calls first.
    const { runtime, first, repository, lastView, saved } = setup();
    runtime.start(first.events);
    expect(turnOf(lastView(ALI))).toBe(0);
    expect(lastView(ALI).deadline).not.toBeNull();

    await expect(runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1)).resolves.toBeNull();

    expect(repository.persist).toHaveBeenCalledTimes(1);
    expect(saved[0]?.version).toBe(1);
    expect(lastView(ALI).version).toBe(1);
    expect(lastView(ALI).legal).toEqual([]);
    expect(turnOf(lastView(NOUR))).toBe(1);
  });

  it('refuses an illegal move with the engine reason, and saves nothing', async () => {
    const { runtime, first, repository, logger } = setup();
    runtime.start(first.events);

    await expect(runtime.act(NOUR, { type: 'NO_DASH_CALL' }, 4)).resolves.toMatchObject({
      clientSeq: 4,
      code: 'ILLEGAL_ACTION',
      reason: 'NOT_YOUR_TURN',
    });
    expect(repository.persist).not.toHaveBeenCalled();
    expect(logger.warn).toHaveBeenCalledWith(
      expect.objectContaining({ seat: 3, move: 'NO_DASH_CALL', reason: 'NOT_YOUR_TURN' }),
    );
    expect(JSON.stringify(logger.warn.mock.calls)).not.toMatch(/hand|deck|salt/);
  });

  it('refuses a player with no seat', async () => {
    const { runtime, first } = setup();
    runtime.start(first.events);
    await expect(runtime.act('stranger', { type: 'NO_DASH_CALL' }, 0)).resolves.toMatchObject({
      code: 'NOT_IN_MATCH',
    });
  });

  it('moves a bot seat after 0.6 to 1.2 seconds', async () => {
    const { runtime, first, repository } = setup();
    runtime.start(first.events);
    await runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1);
    expect(repository.persist).toHaveBeenCalledTimes(1);

    await jest.advanceTimersByTimeAsync(599);
    expect(repository.persist).toHaveBeenCalledTimes(1);
    await jest.advanceTimersByTimeAsync(601);
    expect(repository.persist).toHaveBeenCalledTimes(2);
  });

  it('plays for a player whose turn timer ran out (§5.4)', async () => {
    const { runtime, first, types, events } = setup();
    runtime.start(first.events);

    await jest.advanceTimersByTimeAsync(TURN_MS - 1);
    expect(types()).not.toContain('AUTO_PLAYED');
    await jest.advanceTimersByTimeAsync(1);

    expect(events.find((e) => e.event.type === 'AUTO_PLAYED')?.event).toEqual({
      type: 'AUTO_PLAYED',
      seat: 0,
      reason: 'TIMEOUT',
    });
  });

  it('a move before the timer runs out cancels it', async () => {
    const { runtime, first, types } = setup({ players: [ALI, NOUR, null, null] });
    runtime.start(first.events);
    await jest.advanceTimersByTimeAsync(TURN_MS - 10);
    await runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1);

    await jest.advanceTimersByTimeAsync(20);
    expect(types()).not.toContain('AUTO_PLAYED');
  });

  it('uses the room turn timer unless the timing replaces it', async () => {
    const { runtime, first, types } = setup({ timing: { ...TIMING, turnTimeoutMs: 50 } });
    runtime.start(first.events);
    await jest.advanceTimersByTimeAsync(50);
    expect(types()).toContain('AUTO_PLAYED');
  });

  it('plays an away player at bot speed until they are back, then their clock resumes', async () => {
    const { runtime, first, events } = setup({ players: [ALI, NOUR, null, null] });
    runtime.start(first.events);
    runtime.connected(ALI);
    runtime.connected(ALI);
    runtime.disconnected(ALI);
    // One connection is still open: Ali is at the table.
    await jest.advanceTimersByTimeAsync(1200);
    expect(events.some((e) => e.event.type === 'AUTO_PLAYED')).toBe(false);

    runtime.disconnected(ALI);
    await jest.advanceTimersByTimeAsync(1200);
    expect(events.find((e) => e.event.type === 'AUTO_PLAYED')?.event).toMatchObject({
      seat: 0,
      reason: 'AWAY',
    });

    // Nour (seat 1) drops and comes back before their bot moves: their own clock runs again.
    runtime.disconnected(NOUR);
    expect(runtime.connected(NOUR)).toBe(1);
    await jest.advanceTimersByTimeAsync(1200);
    expect(events.filter((e) => e.event.type === 'AUTO_PLAYED')).toHaveLength(1);
    expect(runtime.connected('stranger')).toBeNull();
    runtime.disconnected('stranger');
  });

  it('a player who left the room is played by a NORMAL bot from then on', async () => {
    const { runtime, first, views, repository } = setup();
    runtime.start(first.events);

    expect(runtime.leave(ALI)).toBe(1);
    expect(runtime.leave('stranger')).toBe(1);
    expect(runtime.players()).toEqual([NOUR]);
    views.length = 0;
    await jest.advanceTimersByTimeAsync(1200);

    expect(repository.persist).toHaveBeenCalledTimes(1);
    expect(views.map((v) => v.userId)).toEqual([NOUR]);
  });

  it('plays a whole match of bots, reveals each deal, and ends it (§2.4, §7)', async () => {
    const { runtime, first, events, repository, onEnded, saved } = setup({
      players: [null, null, null, null],
      rounds: 2,
      seed: 11,
    });
    runtime.start(first.events);

    for (let i = 0; i < 400 && onEnded.mock.calls.length === 0; i += 1) {
      await jest.advanceTimersByTimeAsync(4000);
    }

    expect(onEnded).toHaveBeenCalledWith(runtime);
    expect(repository.finish).toHaveBeenCalledWith(
      MATCH,
      expect.objectContaining({
        totals: expect.any(Array) as unknown,
        ranking: expect.any(Array) as unknown,
      }),
    );
    const reveals = events.filter((e) => e.event.type === 'DECK_REVEALED');
    expect(reveals.length).toBeGreaterThanOrEqual(2);
    const started = events.filter((e) => e.event.type === 'ROUND_STARTED');
    for (const { event } of reveals) {
      const reveal = event as unknown as { roundNumber: number; deckOrder: number[]; salt: string };
      const commitment = started
        .map((s) => s.event as unknown as { roundNumber: number; commitment: string })
        .filter((s) => s.roundNumber === reveal.roundNumber)
        .some((s) => verifyDeck(reveal.deckOrder, reveal.salt, s.commitment));
      expect(commitment).toBe(true);
    }
    expect(events.at(-1)?.event.type).toBe('MATCH_ENDED');
    const kinds = saved.flatMap((s) => s.writes.map((w) => w.kind));
    expect(kinds).toEqual(expect.arrayContaining(['start', 'reveal', 'score']));
    // Nothing is scheduled after the end.
    const calls = repository.persist.mock.calls.length;
    await jest.advanceTimersByTimeAsync(10_000);
    expect(repository.persist).toHaveBeenCalledTimes(calls);
  });

  it('still hands the ended match back when saving the end fails', async () => {
    const { runtime, first, repository, onEnded, logger } = setup({
      players: [null, null, null, null],
      rounds: 1,
    });
    repository.finish.mockRejectedValueOnce(new Error('db down'));
    runtime.start(first.events);
    for (let i = 0; i < 200 && onEnded.mock.calls.length === 0; i += 1) {
      await jest.advanceTimersByTimeAsync(4000);
    }
    expect(onEnded).toHaveBeenCalled();
    expect(logger.error).toHaveBeenCalledWith(expect.anything(), 'Could not end the match');
  });

  it('keeps the state when a save fails, tells the player, and lets the clock retry', async () => {
    const { runtime, first, repository, logger, lastView } = setup();
    runtime.start(first.events);
    repository.persist.mockRejectedValueOnce(new Error('db down'));

    await expect(runtime.act(ALI, { type: 'NO_DASH_CALL' }, 2)).resolves.toMatchObject({
      code: 'INTERNAL_ERROR',
    });
    expect(lastView(ALI).version).toBe(0);
    expect(logger.error).toHaveBeenCalledWith(expect.anything(), 'Could not save a move');

    repository.persist.mockRejectedValueOnce('not an error');
    await expect(runtime.act(ALI, { type: 'NO_DASH_CALL' }, 3)).resolves.toMatchObject({
      code: 'INTERNAL_ERROR',
    });
    await expect(runtime.act(ALI, { type: 'NO_DASH_CALL' }, 4)).resolves.toBeNull();
  });

  it('stops and hands itself back when the stored match moved on', async () => {
    const { runtime, first, repository, onConflict, logger } = setup();
    runtime.start(first.events);
    repository.persist.mockRejectedValueOnce(new SnapshotVersionConflictError(MATCH, 0));

    await expect(runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1)).resolves.toMatchObject({
      code: 'INTERNAL_ERROR',
    });
    expect(onConflict).toHaveBeenCalledWith(runtime);
    expect(logger.warn).toHaveBeenCalledWith({ matchId: MATCH, version: 0 }, 'Match moved on');
    await jest.advanceTimersByTimeAsync(60_000);
    expect(repository.persist).toHaveBeenCalledTimes(1);
  });

  it('does nothing once stopped, and waits for queued moves', async () => {
    const { runtime, first, repository } = setup();
    runtime.start(first.events);
    const move = runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1);
    runtime.stop();
    await runtime.idle();
    await expect(move).resolves.toBeNull();

    await jest.advanceTimersByTimeAsync(60_000);
    expect(repository.persist).toHaveBeenCalledTimes(1);
  });

  it('resumes a restored match: views go out and the clock starts over', async () => {
    const { runtime, views, types } = setup();
    runtime.resume();

    expect(views).toHaveLength(2);
    await jest.advanceTimersByTimeAsync(TURN_MS);
    expect(types()).toContain('AUTO_PLAYED');
  });

  it('a bot move whose turn has passed does nothing', async () => {
    // Ali away: their bot is due in ≤ 1.2 s; Ali moves first, so the bot finds a new version.
    const { runtime, first, repository } = setup({ players: [ALI, NOUR, null, null] });
    runtime.start(first.events);
    runtime.connected(ALI);
    runtime.disconnected(ALI);
    await runtime.act(ALI, { type: 'NO_DASH_CALL' }, 1);
    await jest.advanceTimersByTimeAsync(1200);

    // Nour's clock is 30 s: nothing else moved.
    expect(repository.persist).toHaveBeenCalledTimes(1);
  });
});

describe('roundWritesOf', () => {
  it('reads round rows off the events', () => {
    const rng = new SeededRng(3);
    const config = resolveRuleConfig({ rounds: 1 });
    const { state } = createMatch(config, { rng }, 0);
    const scored = { ...state, round: { ...state.round, caller: 2 } } as unknown as MatchState;
    const events = [
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 0, commitment: 'c' },
      { type: 'TURN', seat: 1 },
      { type: 'DECK_REVEALED', roundNumber: 1, commitment: 'c', deckOrder: [1, 2], salt: 's' },
      { type: 'ROUND_SCORED', roundNumber: 1, scores: [], totals: [0, 0, 0, 0] },
    ] as unknown as MatchEvent[];

    expect(roundWritesOf(estimationGame, scored, events)).toEqual([
      { kind: 'start', number: 1, dealer: 0, commitment: 'c' },
      { kind: 'reveal', number: 1, deckOrder: [1, 2], salt: 's' },
      {
        kind: 'score',
        number: 1,
        call: { caller: 2, contract: null },
        estimates: [null, null, null, null],
        tricks: [0, 0, 0, 0],
        scores: [],
      },
    ]);
    expect(legalMatchActions(state, 1).length).toBeGreaterThan(0);
  });
});
