import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';
import { Prisma } from '../generated/prisma/client';

/** Database access for a player's default house rules (LAM-68). */
@Injectable()
export class RulesRepository {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * The stored default of a player, as saved (unchecked JSON).
   *
   * @returns undefined when the player doesn't exist, null when they keep the standard rules.
   */
  async defaultOf(userId: string): Promise<unknown> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { defaultRuleConfig: true },
    });
    return user === null ? undefined : user.defaultRuleConfig;
  }

  /**
   * Saves (or with null clears) a player's default.
   *
   * @returns false when the player doesn't exist.
   */
  async saveDefault(userId: string, rules: Prisma.InputJsonObject | null): Promise<boolean> {
    const { count } = await this.prisma.user.updateMany({
      where: { id: userId },
      data: { defaultRuleConfig: rules ?? Prisma.DbNull },
    });
    return count > 0;
  }
}
