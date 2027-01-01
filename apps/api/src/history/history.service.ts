import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { z } from 'zod';

import {
  ErrorCode,
  RoomRulesSchema,
  RoundResultSchema,
  StandingSchema,
  TarneebRoundResultSchema,
  TarneebRulesSchema,
  TrixRoundResultSchema,
  TrixRulesSchema,
  type GameType,
  type MatchDetail,
  type MatchHistoryPage,
  type MatchHistoryQuery,
  type MatchSeat,
  type MatchSummary,
  type RoomRules,
  type RoundResult,
  type Standing,
  type TarneebRoundResult,
  type TarneebRules,
  type TrixRoundResult,
  type TrixRules,
} from '@lamma/shared';

import { requireGame, type SupportedGames } from '../game/supported-games';
import {
  HistoryRepository,
  type HistoryCursor,
  type MatchRow,
  type RoundRow,
} from './history.repository';

/** `Match.finalScores` as the match runtime writes it (LAM-59). */
const FinalScoresSchema = z.object({ ranking: z.array(StandingSchema).length(4) });

const CursorSchema = z.tuple([z.iso.datetime(), z.uuid()]);

function encodeCursor(match: { endedAt: Date; id: string }): string {
  return Buffer.from(JSON.stringify([match.endedAt.toISOString(), match.id])).toString('base64url');
}

function decodeCursor(cursor: string | undefined): HistoryCursor | null {
  if (cursor === undefined) {
    return null;
  }
  let raw: unknown;
  try {
    raw = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
  } catch {
    raw = null;
  }
  const parsed = CursorSchema.safeParse(raw);
  if (!parsed.success) {
    throw new BadRequestException({ code: ErrorCode.BAD_REQUEST, message: 'Invalid cursor' });
  }
  const [endedAt, id] = parsed.data;
  return { endedAt: new Date(endedAt), id };
}

function playersOf(match: MatchRow): MatchSeat[] {
  return match.players.map((player) => ({
    seat: player.seat,
    user:
      player.user?.username == null
        ? null
        : {
            id: player.user.id,
            username: player.user.username,
            displayName: player.user.displayName,
            avatarUrl: player.user.avatarUrl,
          },
    botLevel: player.botLevel,
  }));
}

function standingsOf(match: MatchRow): Standing[] | null {
  if (match.finalScores === null) {
    return null;
  }
  return FinalScoresSchema.parse(match.finalScores).ranking;
}

function seatOf(match: MatchRow, userId: string): MatchSeat['seat'] {
  const mine = match.players.find((player) => player.userId === userId);
  if (mine === undefined) {
    throw new Error(`Player is not in match ${match.id}`);
  }
  return mine.seat;
}

/**
 * Estimation's `Round.scores` as the match runtime writes it: the engine's score of each seat, in
 * seat order (LAM-77). The API promises only each total, which is what installed apps read.
 */
const StoredSeatScoresSchema = z.array(z.object({ total: z.number().int() })).length(4);

/** What every game stores the same way: the round's deal, and its tricks as the game counts them. */
function dealOf(round: RoundRow) {
  return {
    number: round.number,
    dealer: round.dealer,
    commitment: round.commitment,
    deckOrder: round.revealedDeck,
    salt: round.revealedSalt,
    call: round.call,
    tricks: round.tricks,
  };
}

function estimationRoundOf(round: RoundRow): RoundResult {
  return RoundResultSchema.parse({
    ...dealOf(round),
    estimates: round.estimates,
    scores:
      round.scores === null
        ? null
        : StoredSeatScoresSchema.parse(round.scores).map((score) => score.total),
  });
}

/** TARNEEB_RULES §6 — stored as the API shows it: the Buyer's bid, and per team tricks and scores. */
function tarneebRoundOf(round: RoundRow): TarneebRoundResult {
  return TarneebRoundResultSchema.parse({ ...dealOf(round), scores: round.scores });
}

/** TRIX_RULES §4–§8 — stored as the API shows it: the king's game, doubles, per seat tricks and scores. */
function trixRoundOf(round: RoundRow): TrixRoundResult {
  return TrixRoundResultSchema.parse({ ...dealOf(round), scores: round.scores });
}

/** Estimation's engine rules as stored in a match's snapshot (`MatchSnapshot` of the engine). */
const StoredSnapshotSchema = z.object({
  match: z.object({
    config: z.object({
      rounds: z.number(),
      minCall: z.number(),
      dashCallEnabled: z.boolean(),
      maxDashCallsPerRound: z.number(),
      allPass: z.enum(['redeal', 'dealerMustCall']),
      // Matches dealt before LAM-68 have no such field: the risk rule was always on then.
      riskRule: z.boolean().optional(),
      turnTimeoutMs: z.number(),
      scoring: z.unknown(),
    }),
  }),
});

/** The Estimation rules in a match's snapshot. */
export function estimationRulesOf(state: unknown): RoomRules | null {
  const stored = StoredSnapshotSchema.safeParse(state);
  if (!stored.success) {
    return null;
  }
  const { config } = stored.data.match;
  const rules = RoomRulesSchema.safeParse({
    rounds: config.rounds,
    minCall: config.minCall,
    dashCall: config.dashCallEnabled,
    maxDashCallsPerRound: config.maxDashCallsPerRound,
    turnSeconds: config.turnTimeoutMs / 1000,
    allPass: config.allPass,
    riskRule: config.riskRule,
    scoring: config.scoring,
  });
  return rules.success ? rules.data : null;
}

/** Tarneeb's engine rules in a match's snapshot; all but the timer are named as in a room's rules. */
const StoredTarneebSnapshotSchema = z.object({
  match: z.object({ config: z.looseObject({ turnTimeoutMs: z.number() }) }),
});

/** The Tarneeb rules in a match's snapshot. */
export function tarneebRulesOf(state: unknown): TarneebRules | null {
  const stored = StoredTarneebSnapshotSchema.safeParse(state);
  if (!stored.success) {
    return null;
  }
  const { turnTimeoutMs, ...config } = stored.data.match.config;
  const rules = TarneebRulesSchema.safeParse({ ...config, turnSeconds: turnTimeoutMs / 1000 });
  return rules.success ? rules.data : null;
}

/** The Trix rules in a match's snapshot; all but the timer are named as in a room's rules. */
export function trixRulesOf(state: unknown): TrixRules | null {
  const stored = StoredTarneebSnapshotSchema.safeParse(state);
  if (!stored.success) {
    return null;
  }
  const { turnTimeoutMs, ...config } = stored.data.match.config;
  const rules = TrixRulesSchema.safeParse({ ...config, turnSeconds: turnTimeoutMs / 1000 });
  return rules.success ? rules.data : null;
}

/** The part of a match's details that depends on its game. */
type DetailOf<G extends GameType> = Pick<
  Extract<MatchDetail, { gameType: G }>,
  'gameType' | 'rounds' | 'rules'
>;

/**
 * Each game stores its rounds and its snapshot in its own format. The rules are the house rules the
 * match was played by (LAM-68), read from the engine state it kept: those it started with, never the
 * room's rules now. Null when the snapshot is gone or unreadable.
 */
const DETAIL_OF: {
  readonly [G in GameType]: (rounds: readonly RoundRow[], state: unknown) => DetailOf<G>;
} = {
  ESTIMATION: (rounds, state) => ({
    gameType: 'ESTIMATION',
    rounds: rounds.map(estimationRoundOf),
    rules: estimationRulesOf(state),
  }),
  TARNEEB: (rounds, state) => ({
    gameType: 'TARNEEB',
    rounds: rounds.map(tarneebRoundOf),
    rules: tarneebRulesOf(state),
  }),
  TRIX: (rounds, state) => ({
    gameType: 'TRIX',
    rounds: rounds.map(trixRoundOf),
    rules: trixRulesOf(state),
  }),
};

/**
 * Match history (LAM-62): a player's finished matches, and any match they played round by round,
 * with each round's commitment and reveal so the app can check the deal.
 */
@Injectable()
export class HistoryService {
  constructor(private readonly history: HistoryRepository) {}

  /**
   * @throws BadRequestException for a cursor this API did not hand out.
   */
  async list(userId: string, query: MatchHistoryQuery): Promise<MatchHistoryPage> {
    const rows = await this.history.finishedOf(userId, decodeCursor(query.cursor), query.limit + 1);
    const page = rows.slice(0, query.limit);
    const items = page.map((match) => this.summaryOf(match, userId));
    const last = page.at(-1);
    return {
      items,
      nextCursor:
        rows.length > query.limit && last?.endedAt != null
          ? encodeCursor({ endedAt: last.endedAt, id: last.id })
          : null,
    };
  }

  /**
   * @throws NotFoundException for a match the caller did not play, so match ids can't be probed.
   * @throws ConflictException `APP_UPDATE_REQUIRED` when the caller's app can't show its game.
   */
  async get(userId: string, matchId: string, games: SupportedGames): Promise<MatchDetail> {
    const match = await this.history.findForPlayer(matchId, userId);
    if (match === null) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Match not found' });
    }
    requireGame(games, match.gameType);
    return {
      id: match.id,
      roomId: match.roomId,
      startedAt: match.startedAt.toISOString(),
      endedAt: match.endedAt?.toISOString() ?? null,
      players: playersOf(match),
      standings: standingsOf(match),
      mySeat: seatOf(match, userId),
      ...DETAIL_OF[match.gameType](match.rounds, match.snapshot?.state),
    };
  }

  private summaryOf(match: MatchRow, userId: string): MatchSummary {
    const standings = standingsOf(match);
    const mySeat = seatOf(match, userId);
    const mine = standings?.find((standing) => standing.seat === mySeat);
    if (match.endedAt === null || standings === null || mine === undefined) {
      throw new Error(`Match ${match.id} is listed as finished but has no final standings`);
    }
    return {
      id: match.id,
      gameType: match.gameType,
      startedAt: match.startedAt.toISOString(),
      endedAt: match.endedAt.toISOString(),
      players: playersOf(match),
      standings,
      mySeat,
      myPlace: mine.place,
    };
  }
}
