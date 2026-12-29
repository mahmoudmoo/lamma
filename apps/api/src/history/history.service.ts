import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { z } from 'zod';

import {
  ErrorCode,
  RoomRulesSchema,
  RoundResultSchema,
  StandingSchema,
  type GameRules,
  type GameType,
  type MatchDetail,
  type MatchHistoryPage,
  type MatchHistoryQuery,
  type MatchSeat,
  type MatchSummary,
  type RoomRules,
  type RoundResult,
  type Standing,
} from '@lamma/shared';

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

/** Each game keeps its round scores in its own format; null until the round is scored. */
const SCORES_OF: Readonly<Record<GameType, (scores: unknown) => number[]>> = {
  ESTIMATION: (scores) => StoredSeatScoresSchema.parse(scores).map((score) => score.total),
};

function roundOf(gameType: GameType, round: RoundRow): RoundResult {
  return RoundResultSchema.parse({
    number: round.number,
    dealer: round.dealer,
    commitment: round.commitment,
    deckOrder: round.revealedDeck,
    salt: round.revealedSalt,
    call: round.call,
    estimates: round.estimates,
    tricks: round.tricks,
    // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
    scores: round.scores === null ? null : SCORES_OF[gameType](round.scores),
  });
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

function estimationRulesOf(state: unknown): RoomRules | null {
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

/** Each game keeps its rules in its own snapshot format. */
const RULES_OF: Readonly<Record<GameType, (state: unknown) => GameRules | null>> = {
  ESTIMATION: estimationRulesOf,
};

/**
 * The house rules a match was played by (LAM-68), read from the engine state it kept: the rules it
 * started with, never the room's rules now. Null when the snapshot is gone or unreadable.
 */
export function rulesOf(gameType: GameType, state: unknown): GameRules | null {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return RULES_OF[gameType](state);
}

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
   */
  async get(userId: string, matchId: string): Promise<MatchDetail> {
    const match = await this.history.findForPlayer(matchId, userId);
    if (match === null) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Match not found' });
    }
    return {
      id: match.id,
      roomId: match.roomId,
      gameType: match.gameType,
      startedAt: match.startedAt.toISOString(),
      endedAt: match.endedAt?.toISOString() ?? null,
      players: playersOf(match),
      standings: standingsOf(match),
      mySeat: seatOf(match, userId),
      rounds: match.rounds.map((round) => roundOf(match.gameType, round)),
      rules: rulesOf(match.gameType, match.snapshot?.state),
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
