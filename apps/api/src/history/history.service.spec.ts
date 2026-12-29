import { HttpException } from '@nestjs/common';

import {
  createMatch,
  DEFAULT_RULE_CONFIG,
  estimationGame,
  resolveRuleConfig,
  resolveTarneebRuleConfig,
  type RuleConfigOverrides,
  scoreRound,
  tarneebGame,
} from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';
import { DEFAULT_TARNEEB_RULES, STANDARD_SCORING_RULES } from '@lamma/shared';

import { estimationRulesOf, HistoryService, tarneebRulesOf } from './history.service';

import type { HistoryRepository, MatchRow, RoundRow } from './history.repository';

const ME = '11111111-1111-4111-8111-111111111111';
const YOU = '22222222-2222-4222-8222-222222222222';
const M1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ROOM = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const M2 = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const ALL_GAMES = ['ESTIMATION', 'TARNEEB'] as const;
const STARTED = new Date('2026-12-18T16:00:00.000Z');
const ENDED = new Date('2026-12-18T16:40:00.000Z');
const RANKING = [
  { seat: 1, total: 40, place: 1 },
  { seat: 0, total: 31, place: 2 },
  { seat: 2, total: 31, place: 2 },
  { seat: 3, total: -5, place: 4 },
];

const user = (id: string, username: string | null = 'ali') => ({
  id,
  username,
  displayName: 'Ali',
  avatarUrl: null,
});

function match(overrides: Partial<MatchRow> = {}): MatchRow {
  return {
    id: M1,
    roomId: ROOM,
    gameType: 'ESTIMATION',
    startedAt: STARTED,
    endedAt: ENDED,
    finalScores: { totals: [31, 40, 31, -5], ranking: RANKING },
    players: [
      { seat: 0, userId: ME, botLevel: null, user: user(ME) },
      { seat: 1, userId: YOU, botLevel: null, user: user(YOU, null) },
      { seat: 2, userId: null, botLevel: 'NORMAL', user: null },
      { seat: 3, userId: null, botLevel: null, user: null },
    ],
    ...overrides,
  };
}

const DEALT: RoundRow = {
  number: 2,
  dealer: 1,
  commitment: 'c2',
  revealedDeck: null,
  revealedSalt: null,
  call: null,
  estimates: null,
  tricks: null,
  scores: null,
};
const SCORED: RoundRow = {
  number: 1,
  dealer: 0,
  commitment: 'c1',
  revealedDeck: Array.from({ length: 52 }, (_, card) => card),
  revealedSalt: 'salt',
  call: { caller: 1, contract: { tricks: 5, trump: 'hearts' } },
  estimates: [3, 5, 0, null],
  tricks: [3, 5, 1, 4],
  // What the runtime stores: the engine's score of each seat.
  scores: scoreRound(
    {
      caller: 1,
      balance: 'under',
      seats: [
        { estimate: 3, tricks: 3, dashCall: false },
        { estimate: 5, tricks: 5, dashCall: false },
        { estimate: 0, tricks: 1, dashCall: false },
        { estimate: 2, tricks: 4, dashCall: false },
      ],
    },
    DEFAULT_RULE_CONFIG,
  ),
};
const TOTALS = (SCORED.scores as { total: number }[]).map((score) => score.total);

/** A snapshot as the runtime saves it, for a match dealt with these rules. */
function snapshotOf(overrides: RuleConfigOverrides): object {
  const { state } = createMatch(resolveRuleConfig(overrides), { rng: new SeededRng(3) }, 0);
  return estimationGame.toSnapshot(state) as object;
}

function setup() {
  const repository = { finishedOf: jest.fn(), findForPlayer: jest.fn() };
  return { repository, service: new HistoryService(repository as unknown as HistoryRepository) };
}

async function rejection(promise: Promise<unknown>): Promise<{ status: number; code: string }> {
  try {
    await promise;
  } catch (error) {
    if (error instanceof HttpException) {
      return { status: error.getStatus(), code: (error.getResponse() as { code: string }).code };
    }
    throw error;
  }
  throw new Error('expected a rejection');
}

describe('HistoryService', () => {
  it('lists finished matches with my seat and place, and a cursor while there are more', async () => {
    const { repository, service } = setup();
    repository.finishedOf.mockResolvedValueOnce([match(), match({ id: M2 })]);

    const page = await service.list(ME, { limit: 1 });

    expect(repository.finishedOf).toHaveBeenCalledWith(ME, null, 2);
    expect(page.items).toEqual([
      {
        id: M1,
        gameType: 'ESTIMATION',
        startedAt: STARTED.toISOString(),
        endedAt: ENDED.toISOString(),
        players: [
          { seat: 0, user: user(ME), botLevel: null },
          // A player without a username shows no profile.
          { seat: 1, user: null, botLevel: null },
          { seat: 2, user: null, botLevel: 'NORMAL' },
          { seat: 3, user: null, botLevel: null },
        ],
        standings: RANKING,
        mySeat: 0,
        myPlace: 2,
      },
    ]);
    expect(page.nextCursor).not.toBeNull();

    repository.finishedOf.mockResolvedValueOnce([match({ id: M2 })]);
    const next = await service.list(ME, { limit: 1, cursor: page.nextCursor ?? '' });

    expect(repository.finishedOf).toHaveBeenLastCalledWith(ME, { endedAt: ENDED, id: M1 }, 2);
    expect(next).toMatchObject({ items: [{ id: M2 }], nextCursor: null });
  });

  it('refuses a cursor it did not hand out', async () => {
    const { service } = setup();
    const bad = Buffer.from(JSON.stringify(['yesterday', 'x'])).toString('base64url');

    for (const cursor of ['%%%', bad]) {
      await expect(rejection(service.list(ME, { limit: 5, cursor }))).resolves.toEqual({
        status: 400,
        code: 'BAD_REQUEST',
      });
    }
  });

  it('fails loudly on a listed match without final standings', async () => {
    const { repository, service } = setup();
    repository.finishedOf.mockResolvedValueOnce([match({ finalScores: null })]);

    await expect(service.list(ME, { limit: 5 })).rejects.toThrow('no final standings');
  });

  it('shows a match round by round to its players only', async () => {
    const { repository, service } = setup();
    repository.findForPlayer
      .mockResolvedValueOnce({ ...match(), rounds: [SCORED, DEALT], snapshot: null })
      .mockResolvedValueOnce(null);

    await expect(service.get(ME, M1, ALL_GAMES)).resolves.toEqual({
      id: M1,
      roomId: ROOM,
      gameType: 'ESTIMATION',
      startedAt: STARTED.toISOString(),
      endedAt: ENDED.toISOString(),
      players: expect.any(Array) as unknown,
      standings: RANKING,
      mySeat: 0,
      rounds: [
        {
          number: 1,
          dealer: 0,
          commitment: 'c1',
          deckOrder: SCORED.revealedDeck,
          salt: 'salt',
          call: SCORED.call,
          estimates: SCORED.estimates,
          tricks: SCORED.tricks,
          scores: TOTALS,
        },
        {
          number: 2,
          dealer: 1,
          commitment: 'c2',
          deckOrder: null,
          salt: null,
          call: null,
          estimates: null,
          tricks: null,
          scores: null,
        },
      ],
      rules: null,
    });
    expect(repository.findForPlayer).toHaveBeenCalledWith(M1, ME);
    await expect(rejection(service.get(YOU, M1, ALL_GAMES))).resolves.toEqual({
      status: 404,
      code: 'NOT_FOUND',
    });
  });

  it('shows a Tarneeb match by team, to an app that knows the game (LAM-74)', async () => {
    const { repository, service } = setup();
    // TARNEEB_RULES §7 — partners share their total and their place.
    const ranking = [
      { seat: 1, total: 33, place: 1 },
      { seat: 3, total: 33, place: 1 },
      { seat: 0, total: -4, place: 3 },
      { seat: 2, total: -4, place: 3 },
    ];
    const call = { buyer: 1, contract: { tricks: 8, trump: 'hearts' } };
    const { state } = tarneebGame.start(
      resolveTarneebRuleConfig({ targetScore: 41 }),
      { rng: new SeededRng(3) },
      0,
    );
    const row = {
      ...match({ gameType: 'TARNEEB', finalScores: { totals: [-4, 33], ranking } }),
      rounds: [{ ...SCORED, call, estimates: null, tricks: [3, 10], scores: [0, 10] }, DEALT],
      snapshot: { state: tarneebGame.toSnapshot(state) },
    };
    repository.findForPlayer.mockResolvedValue(row);
    repository.finishedOf.mockResolvedValue([row]);

    const detail = await service.get(ME, M1, ALL_GAMES);
    expect(detail).toMatchObject({
      gameType: 'TARNEEB',
      standings: ranking,
      rounds: [
        { number: 1, call, tricks: [3, 10], scores: [0, 10] },
        { number: 2, call: null, tricks: null, scores: null },
      ],
      rules: { ...DEFAULT_TARNEEB_RULES, targetScore: 41 },
    });
    expect(detail.rounds[0]).not.toHaveProperty('estimates');

    await expect(rejection(service.get(ME, M1, ['ESTIMATION']))).resolves.toEqual({
      status: 409,
      code: 'APP_UPDATE_REQUIRED',
    });
    await expect(service.list(ME, { limit: 5 })).resolves.toMatchObject({
      items: [{ gameType: 'TARNEEB', myPlace: 3, standings: ranking }],
    });
  });

  it('shows a match still being played without standings', async () => {
    const { repository, service } = setup();
    repository.findForPlayer.mockResolvedValueOnce({
      ...match({ endedAt: null, finalScores: null }),
      rounds: [DEALT],
      snapshot: null,
    });

    await expect(service.get(ME, M1, ALL_GAMES)).resolves.toMatchObject({
      endedAt: null,
      standings: null,
    });
  });

  it('fails loudly when the player is missing from the match it was found by', async () => {
    const { repository, service } = setup();
    repository.findForPlayer.mockResolvedValueOnce({ ...match(), rounds: [], snapshot: null });

    await expect(service.get(YOU.replace('2', '3'), M1, ALL_GAMES)).rejects.toThrow('not in match');
  });
});

describe('the rules in a snapshot', () => {
  const rules = {
    rounds: 9,
    minCall: 5,
    dashCallEnabled: false,
    maxDashCallsPerRound: 1,
    allPass: 'dealerMustCall',
    riskRule: false,
    turnTimeoutMs: 45_000,
    scoring: { ...STANDARD_SCORING_RULES, dashCall: 70 },
  } as const;
  const expected = {
    rounds: 9,
    minCall: 5,
    dashCall: false,
    maxDashCallsPerRound: 1,
    turnSeconds: 45,
    allPass: 'dealerMustCall',
    riskRule: false,
    scoring: { ...STANDARD_SCORING_RULES, dashCall: 70 },
  };

  it('reads the rules a match started with from its snapshot', () => {
    expect(estimationRulesOf(snapshotOf(rules))).toEqual(expected);
  });

  it('reads a match dealt before the risk rule could be turned off', () => {
    const snapshot = snapshotOf(rules) as { match: { config: { riskRule?: boolean } } };
    delete snapshot.match.config.riskRule;

    expect(estimationRulesOf(snapshot)).toEqual({ ...expected, riskRule: true });
  });

  it('reads a match of its own game only', () => {
    const { state } = tarneebGame.start(resolveTarneebRuleConfig(), { rng: new SeededRng(3) }, 0);
    const tarneeb = tarneebGame.toSnapshot(state);

    expect(tarneebRulesOf(tarneeb)).toEqual(DEFAULT_TARNEEB_RULES);
    expect(estimationRulesOf(tarneeb)).toBeNull();
    expect(tarneebRulesOf(snapshotOf(rules))).toBeNull();
    expect(tarneebRulesOf(undefined)).toBeNull();
  });

  it('gives null for a missing or unreadable state', () => {
    const broken = snapshotOf(rules) as { match: { config: { rounds: unknown } } };
    broken.match.config.rounds = 'x';

    expect(estimationRulesOf(undefined)).toBeNull();
    expect(estimationRulesOf(broken)).toBeNull();
    // A turn timer no room can have.
    expect(estimationRulesOf(snapshotOf({ ...rules, turnTimeoutMs: 12_000 }))).toBeNull();
  });
});
