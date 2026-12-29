import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';
import { PUBLIC_USER_SELECT, type SelectedUser } from '../friends/friends.repository';
import { Prisma, type BotLevel, type GameType } from '../generated/prisma/client';

/** A seat of a match as it was dealt. */
export interface MatchSeatRow {
  seat: number;
  userId: string | null;
  botLevel: BotLevel | null;
  user: SelectedUser | null;
}

export interface MatchRow {
  id: string;
  /** The room the match was played in; its lobby is where a rematch starts. */
  roomId: string;
  gameType: GameType;
  startedAt: Date;
  endedAt: Date | null;
  finalScores: unknown;
  players: MatchSeatRow[];
}

export interface RoundRow {
  number: number;
  dealer: number;
  commitment: string;
  revealedDeck: unknown;
  revealedSalt: string | null;
  call: unknown;
  estimates: unknown;
  tricks: unknown;
  scores: unknown;
}

/** Where a history page starts: after this match, in newest-first order. */
export interface HistoryCursor {
  endedAt: Date;
  id: string;
}

const MATCH_SELECT = {
  id: true,
  roomId: true,
  gameType: true,
  startedAt: true,
  endedAt: true,
  finalScores: true,
  players: {
    select: { seat: true, userId: true, botLevel: true, user: { select: PUBLIC_USER_SELECT } },
    orderBy: { seat: 'asc' },
  },
} satisfies Prisma.MatchSelect;

const ROUND_SELECT = {
  number: true,
  dealer: true,
  commitment: true,
  revealedDeck: true,
  revealedSalt: true,
  call: true,
  estimates: true,
  tricks: true,
  scores: true,
} satisfies Prisma.RoundSelect;

/** Match history (LAM-62): read only, and always through the seats a player held. */
@Injectable()
export class HistoryRepository {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * A player's finished matches, newest first, `take` at most, after `cursor`. Abandoned matches
   * (ended without final scores) are left out.
   */
  finishedOf(userId: string, cursor: HistoryCursor | null, take: number): Promise<MatchRow[]> {
    const after: Prisma.MatchWhereInput =
      cursor === null
        ? {}
        : {
            OR: [
              { endedAt: { lt: cursor.endedAt } },
              { endedAt: cursor.endedAt, id: { lt: cursor.id } },
            ],
          };
    return this.prisma.match.findMany({
      where: {
        players: { some: { userId } },
        endedAt: { not: null },
        finalScores: { not: Prisma.DbNull },
        ...after,
      },
      select: MATCH_SELECT,
      orderBy: [{ endedAt: 'desc' }, { id: 'desc' }],
      take,
    });
  }

  /** A match with its rounds, only if the player held one of its seats; null otherwise. */
  async findForPlayer(
    matchId: string,
    userId: string,
  ): Promise<(MatchRow & { rounds: RoundRow[]; snapshot: { state: unknown } | null }) | null> {
    return this.prisma.match.findFirst({
      where: { id: matchId, players: { some: { userId } } },
      select: {
        ...MATCH_SELECT,
        rounds: { select: ROUND_SELECT, orderBy: { number: 'asc' } },
        snapshot: { select: { state: true } },
      },
    });
  }
}
