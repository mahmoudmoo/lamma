import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';
import { Prisma, type GameType } from '../generated/prisma/client';

/**
 * Where each game keeps a player's default. One column per game, so saving the rules of one game can
 * never overwrite another's, and Estimation's stay where they were before LAM-71.
 */
const COLUMN_OF = {
  ESTIMATION: 'defaultRuleConfig',
  TARNEEB: 'defaultTarneebRules',
  TRIX: 'defaultTrixRules',
} as const satisfies Record<GameType, keyof Prisma.UserSelect>;

/** Database access for a player's default house rules (LAM-68). */
@Injectable()
export class RulesRepository {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * The stored default of a player for one game, as saved (unchecked JSON).
   *
   * @returns undefined when the player doesn't exist, null when they keep the standard rules.
   */
  async defaultOf(userId: string, gameType: GameType): Promise<unknown> {
    // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
    const column = COLUMN_OF[gameType];
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { [column]: true },
    });
    // eslint-disable-next-line security/detect-object-injection -- the column selected above
    return user === null ? undefined : user[column];
  }

  /**
   * Saves (or with null clears) a player's default for one game.
   *
   * @returns false when the player doesn't exist.
   */
  async saveDefault(
    userId: string,
    gameType: GameType,
    rules: Prisma.InputJsonObject | null,
  ): Promise<boolean> {
    const { count } = await this.prisma.user.updateMany({
      where: { id: userId },
      // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
      data: { [COLUMN_OF[gameType]]: rules ?? Prisma.DbNull },
    });
    return count > 0;
  }
}
