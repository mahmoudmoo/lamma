import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';

import type { GameSnapshot, Prisma } from '../generated/prisma/client';

/**
 * A snapshot write lost the race: another writer saved `matchId` after this one read
 * `expectedVersion`. The caller must reload the snapshot and re-apply its move (or reject it);
 * overwriting would silently drop the other writer's move.
 */
export class SnapshotVersionConflictError extends Error {
  constructor(
    readonly matchId: string,
    readonly expectedVersion: number,
  ) {
    super(`Game snapshot of match ${matchId} is no longer at version ${expectedVersion}`);
    this.name = 'SnapshotVersionConflictError';
  }
}

/**
 * Persists the live game state of a match (Standards §9: snapshotted after every move so a
 * restart restores every game) with optimistic concurrency on `version`.
 *
 * Why optimistic and not a row lock: writes come from one API instance and almost never collide;
 * when they do (a move racing a turn-timeout bot move, or a second instance during a deploy
 * overlap), the stale writer must find out instead of overwriting a newer state.
 */
@Injectable()
export class GameSnapshotRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** The first snapshot of a match, at version 0. */
  create(matchId: string, state: Prisma.InputJsonValue): Promise<GameSnapshot> {
    return this.prisma.gameSnapshot.create({ data: { matchId, state } });
  }

  findByMatch(matchId: string): Promise<GameSnapshot | null> {
    return this.prisma.gameSnapshot.findUnique({ where: { matchId } });
  }

  /**
   * Writes `state` only if the stored snapshot is still at `expectedVersion`, in one conditional
   * UPDATE (no read-then-write window), and bumps the version.
   *
   * @returns the new version.
   * @throws SnapshotVersionConflictError when the snapshot moved on (or does not exist).
   */
  async save(
    matchId: string,
    state: Prisma.InputJsonValue,
    expectedVersion: number,
  ): Promise<number> {
    const { count } = await this.prisma.gameSnapshot.updateMany({
      where: { matchId, version: expectedVersion },
      data: { state, version: { increment: 1 } },
    });
    if (count === 0) {
      throw new SnapshotVersionConflictError(matchId, expectedVersion);
    }
    return expectedVersion + 1;
  }
}
