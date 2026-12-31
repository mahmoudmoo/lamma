import { Injectable } from '@nestjs/common';

import { placeReward } from '@lamma/shared';

import { PrismaService } from '../database/prisma.service';
import { SnapshotVersionConflictError } from '../game/game-snapshot.repository';
import { GameType, Prisma, RoomStatus, type BotLevel } from '../generated/prisma/client';

/** A seat of the match's table, as the room holds it now. */
export interface MatchSeatRecord {
  seat: number;
  userId: string | null;
  isBot: boolean;
  botLevel: BotLevel | null;
}

/** A match the runtime can run: its room, rules, table and (once dealt) its snapshot. */
export interface MatchRecord {
  id: string;
  roomId: string;
  hostId: string;
  /** The match's own game, which is also the one that reads its snapshot. */
  gameType: GameType;
  ruleConfig: unknown;
  seats: MatchSeatRecord[];
  snapshot: { state: unknown; version: number } | null;
}

/**
 * What a move changes in the `Round` table, besides the snapshot. A redeal (GAME_RULES §3.6)
 * keeps its round number, so `start` overwrites the voided deal's row: its commitment and reveal
 * were already sent to every seat in `match:event`.
 */
export type RoundWrite =
  | { kind: 'start'; number: number; dealer: number; commitment: string }
  | { kind: 'reveal'; number: number; deckOrder: readonly number[]; salt: string }
  | {
      kind: 'score';
      number: number;
      /** What the game has no such thing as is left out, and its column stays null. */
      call?: Prisma.InputJsonValue;
      estimates?: Prisma.InputJsonValue;
      tricks?: Prisma.InputJsonValue;
      scores: Prisma.InputJsonValue;
    };

const MATCH_SELECT = {
  id: true,
  roomId: true,
  gameType: true,
  room: {
    select: {
      hostId: true,
      ruleConfig: true,
      seats: {
        select: { seat: true, userId: true, isBot: true, botLevel: true },
        orderBy: { seat: 'asc' },
      },
    },
  },
  snapshot: { select: { state: true, version: true } },
} satisfies Prisma.MatchSelect;

type SelectedMatch = Prisma.MatchGetPayload<{ select: typeof MATCH_SELECT }>;

function toMatchRecord(match: SelectedMatch): MatchRecord {
  return {
    id: match.id,
    roomId: match.roomId,
    hostId: match.room.hostId,
    gameType: match.gameType,
    ruleConfig: match.room.ruleConfig,
    seats: match.room.seats,
    snapshot: match.snapshot,
  };
}

/**
 * Storage of live matches (LAM-59): the snapshot after every move (Standards §9) and the `Round`
 * rows that let anyone check a deal later. Each move is one transaction, so the snapshot and its
 * rounds never disagree.
 */
@Injectable()
export class MatchRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** A match that has not ended and whose room is still playing, or null. */
  async findLive(matchId: string): Promise<MatchRecord | null> {
    const match = await this.prisma.match.findFirst({
      where: { id: matchId, endedAt: null, room: { status: RoomStatus.PLAYING } },
      select: MATCH_SELECT,
    });
    return match === null ? null : toMatchRecord(match);
  }

  /** Every match a restart should pick up again: dealt, not ended, room still playing. */
  async liveMatchIds(): Promise<string[]> {
    const matches = await this.prisma.match.findMany({
      where: { endedAt: null, room: { status: RoomStatus.PLAYING }, snapshot: { isNot: null } },
      select: { id: true },
      orderBy: { startedAt: 'asc' },
    });
    return matches.map((match) => match.id);
  }

  /** The first deal: snapshot at version 0 plus its round row. */
  async begin(
    matchId: string,
    state: Prisma.InputJsonValue,
    writes: readonly RoundWrite[],
  ): Promise<number> {
    await this.prisma.$transaction(async (tx) => {
      await tx.gameSnapshot.create({ data: { matchId, state } });
      await applyWrites(tx, matchId, writes);
    });
    return 0;
  }

  /**
   * Saves the state after a move, only if the snapshot is still at `expectedVersion`.
   *
   * @returns the new version.
   * @throws SnapshotVersionConflictError when another writer moved the match on.
   */
  async persist(
    matchId: string,
    state: Prisma.InputJsonValue,
    expectedVersion: number,
    writes: readonly RoundWrite[],
  ): Promise<number> {
    await this.prisma.$transaction(async (tx) => {
      const { count } = await tx.gameSnapshot.updateMany({
        where: { matchId, version: expectedVersion },
        data: { state, version: { increment: 1 } },
      });
      if (count === 0) {
        throw new SnapshotVersionConflictError(matchId, expectedVersion);
      }
      await applyWrites(tx, matchId, writes);
    });
    return expectedVersion + 1;
  }

  /**
   * GAME_RULES §7 — ends the match with its final scores and sends the room back to its lobby,
   * where the players press Ready again for a rematch (the host is always ready).
   */
  async finish(matchId: string, finalScores: Prisma.InputJsonValue): Promise<void> {
    await this.prisma.$transaction(async (tx) => {
      const match = await tx.match.update({
        where: { id: matchId },
        data: { endedAt: new Date(), finalScores },
        select: { roomId: true, gameType: true, room: { select: { hostId: true } } },
      });
      if (match.gameType === GameType.ESTIMATION) {
        await awardPlaces(tx, matchId, finalScores);
      }
      await tx.room.update({ where: { id: match.roomId }, data: { status: RoomStatus.LOBBY } });
      await tx.roomSeat.updateMany({
        where: { roomId: match.roomId, userId: { not: null } },
        data: { ready: false },
      });
      await tx.roomSeat.updateMany({
        where: { roomId: match.roomId, userId: match.room.hostId },
        data: { ready: true },
      });
    });
  }

  /** Ends a match nobody is left to play (its room closed), without final scores. */
  async abandon(matchId: string): Promise<void> {
    await this.prisma.match.updateMany({
      where: { id: matchId, endedAt: null },
      data: { endedAt: new Date() },
    });
  }
}

/**
 * Dec 31 (Mahmoud): every player who was dealt a seat gains or loses rating, and may earn coins, by
 * the place their seat finished (`placeReward`); a seat a bot took over still counts for whoever was
 * dealt it, so leaving early never dodges the Koz. Bots score nothing. Runs once, inside the
 * transaction that ends the match.
 */
async function awardPlaces(
  tx: Prisma.TransactionClient,
  matchId: string,
  finalScores: Prisma.InputJsonValue,
): Promise<void> {
  const ranking = (finalScores as { ranking?: unknown }).ranking;
  if (!Array.isArray(ranking)) return;
  const placeOf = new Map<number, number>();
  for (const row of ranking as { seat?: unknown; place?: unknown }[]) {
    if (typeof row.seat === 'number' && typeof row.place === 'number') {
      placeOf.set(row.seat, row.place);
    }
  }
  const players = await tx.matchPlayer.findMany({
    where: { matchId, userId: { not: null }, ratingChange: null },
    select: { id: true, seat: true, userId: true },
  });
  for (const player of players) {
    const place = placeOf.get(player.seat);
    if (place === undefined || player.userId === null) continue;
    const { rating, coins } = placeReward(place);
    await tx.matchPlayer.update({
      where: { id: player.id },
      data: { ratingChange: rating, coinsEarned: coins },
    });
    await tx.user.update({
      where: { id: player.userId },
      data: { rating: { increment: rating }, coins: { increment: coins } },
    });
  }
}

async function applyWrites(
  tx: Prisma.TransactionClient,
  matchId: string,
  writes: readonly RoundWrite[],
): Promise<void> {
  for (const write of writes) {
    const where = { matchId_number: { matchId, number: write.number } };
    switch (write.kind) {
      case 'start': {
        const deal = { dealer: write.dealer, commitment: write.commitment };
        const cleared = {
          revealedDeck: Prisma.DbNull,
          revealedSalt: null,
          call: Prisma.DbNull,
          estimates: Prisma.DbNull,
          tricks: Prisma.DbNull,
          scores: Prisma.DbNull,
        };
        await tx.round.upsert({
          where,
          create: { matchId, number: write.number, ...deal },
          update: { ...deal, ...cleared },
        });
        break;
      }
      case 'reveal':
        await tx.round.update({
          where,
          data: { revealedDeck: [...write.deckOrder], revealedSalt: write.salt },
        });
        break;
      case 'score':
        await tx.round.update({
          where,
          data: {
            call: write.call ?? Prisma.DbNull,
            estimates: write.estimates ?? Prisma.DbNull,
            tricks: write.tricks ?? Prisma.DbNull,
            scores: write.scores,
          },
        });
        break;
    }
  }
}
