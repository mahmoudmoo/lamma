import {
  MATCH_HISTORY_MAX_PAGE_SIZE,
  MATCH_HISTORY_PAGE_SIZE,
  MatchDetailSchema,
  MatchHistoryPageSchema,
  MatchHistoryQuerySchema,
  MatchIdParamSchema,
  MatchSeatSchema,
  MatchSummarySchema,
  RoundResultSchema,
  StandingSchema,
} from './history';
import { DEFAULT_ROOM_RULES, DEFAULT_TARNEEB_RULES } from './rules';

const ID = '7d1b2c64-34a8-4c5e-9a2f-3f2a9b8c1d10';
const USER = { id: ID, username: 'ali', displayName: 'Ali', avatarUrl: null };
const PLAYERS = [
  { seat: 0, user: USER, botLevel: null },
  { seat: 1, user: null, botLevel: 'NORMAL' },
  { seat: 2, user: null, botLevel: 'EASY' },
  { seat: 3, user: null, botLevel: null },
];
const STANDINGS = [
  { seat: 2, total: 40, place: 1 },
  { seat: 0, total: 31, place: 2 },
  { seat: 1, total: 31, place: 2 },
  { seat: 3, total: -5, place: 4 },
];
const AT = '2026-12-18T17:00:00.000Z';

describe('match history', () => {
  it('pages twenty matches by default and fifty at most', () => {
    expect(MatchHistoryQuerySchema.parse({ mine: '1' })).toEqual({
      mine: '1',
      limit: MATCH_HISTORY_PAGE_SIZE,
    });
    expect(MatchHistoryQuerySchema.parse({ cursor: 'abc', limit: '5' })).toEqual({
      cursor: 'abc',
      limit: 5,
    });
    expect(
      MatchHistoryQuerySchema.safeParse({ limit: MATCH_HISTORY_MAX_PAGE_SIZE + 1 }).success,
    ).toBe(false);
    expect(MatchHistoryQuerySchema.safeParse({ mine: '0' }).success).toBe(false);
    expect(MatchIdParamSchema.safeParse({ id: 'nope' }).success).toBe(false);
  });

  it('describes a seat as a player, a bot, or a deleted account', () => {
    for (const seat of PLAYERS) {
      expect(MatchSeatSchema.parse(seat)).toEqual(seat);
    }
    expect(StandingSchema.safeParse({ seat: 0, total: 1, place: 5 }).success).toBe(false);
  });

  it('lists a finished match with the caller place', () => {
    const summary = {
      id: ID,
      gameType: 'ESTIMATION',
      startedAt: AT,
      endedAt: AT,
      players: PLAYERS,
      standings: STANDINGS,
      mySeat: 0,
      myPlace: 2,
    };
    expect(MatchSummarySchema.parse(summary)).toEqual(summary);
    expect(MatchHistoryPageSchema.parse({ items: [summary], nextCursor: null }).items).toHaveLength(
      1,
    );
  });

  it('shows a round before and after it is revealed and scored', () => {
    const dealt = {
      number: 1,
      dealer: 3,
      commitment: 'c0ffee',
      deckOrder: null,
      salt: null,
      call: null,
      estimates: null,
      tricks: null,
      scores: null,
    };
    const scored = {
      ...dealt,
      deckOrder: Array.from({ length: 52 }, (_, card) => card),
      salt: 'salt',
      call: { caller: 1, contract: { tricks: 5, trump: 'hearts' } },
      estimates: [3, 5, 0, null],
      tricks: [3, 5, 1, 4],
      scores: [13, 15, -1, -4],
    };
    expect(RoundResultSchema.parse(dealt)).toEqual(dealt);
    expect(RoundResultSchema.parse(scored)).toEqual(scored);
    expect(RoundResultSchema.safeParse({ ...scored, deckOrder: [1, 2] }).success).toBe(false);

    const detail = {
      id: ID,
      roomId: ID,
      gameType: 'ESTIMATION',
      startedAt: AT,
      endedAt: null,
      players: PLAYERS,
      standings: null,
      mySeat: 0,
      rounds: [scored, dealt],
      rules: DEFAULT_ROOM_RULES,
    };
    expect(MatchDetailSchema.parse(detail)).toEqual(detail);
    expect(MatchDetailSchema.parse({ ...detail, rules: null }).rules).toBeNull();
    expect(MatchDetailSchema.safeParse({ ...detail, rules: undefined }).success).toBe(false);
  });

  it('shows a Tarneeb match by team (LAM-74)', () => {
    const deal = { dealer: 3, commitment: 'c0ffee', deckOrder: null, salt: null };
    const detail = {
      id: ID,
      roomId: ID,
      gameType: 'TARNEEB',
      startedAt: AT,
      endedAt: AT,
      players: PLAYERS,
      standings: STANDINGS,
      mySeat: 0,
      rounds: [
        {
          number: 1,
          ...deal,
          call: { buyer: 1, contract: { tricks: 8, trump: 'hearts' } },
          tricks: [5, 8],
          scores: [0, 8],
        },
        { number: 2, ...deal, call: null, tricks: null, scores: null },
      ],
      rules: DEFAULT_TARNEEB_RULES,
    };
    expect(MatchDetailSchema.parse(detail)).toEqual(detail);
    expect(MatchDetailSchema.safeParse({ ...detail, rules: DEFAULT_ROOM_RULES }).success).toBe(
      false,
    );
    expect(MatchDetailSchema.safeParse({ ...detail, gameType: 'ESTIMATION' }).success).toBe(false);
  });
});
