import { Injectable, Logger, UnauthorizedException } from '@nestjs/common';

import {
  ErrorCode,
  rulesSchemaFor,
  standardRulesFor,
  type DefaultRules,
  type GameRules,
  type GameType,
} from '@lamma/shared';

import { RulesRepository } from './rules.repository';

function accountGone(): UnauthorizedException {
  return new UnauthorizedException({
    code: ErrorCode.UNAUTHORIZED,
    message: 'This account no longer exists',
  });
}

/**
 * House rules (LAM-68): the standard rules, and the default a host saves so the next room they open
 * starts with their group's rules. Each game has its own (LAM-71).
 */
@Injectable()
export class RulesService {
  private readonly logger = new Logger(RulesService.name);

  constructor(private readonly rules: RulesRepository) {}

  standard(gameType: GameType): GameRules {
    return standardRulesFor(gameType);
  }

  /**
   * The rules a player's new rooms of this game start with: their saved default, else the standard rules. A
   * saved default that no longer validates (the bounds changed since) falls back to the standard
   * rules rather than blocking the player from opening a room.
   *
   * @throws UnauthorizedException when the account no longer exists.
   */
  async defaultFor(userId: string, gameType: GameType): Promise<DefaultRules> {
    const stored = await this.rules.defaultOf(userId, gameType);
    if (stored === undefined) {
      throw accountGone();
    }
    const standard = { ruleConfig: standardRulesFor(gameType), custom: false };
    if (stored === null) {
      return standard;
    }
    const parsed = rulesSchemaFor(gameType).safeParse(stored);
    if (!parsed.success) {
      this.logger.warn(
        { userId, gameType },
        'A saved default rule set no longer validates; using standard',
      );
      return standard;
    }
    return { ruleConfig: parsed.data, custom: true };
  }

  /** Saves the caller's default for a game; already validated by `RulesBodySchema`. */
  async saveDefault(
    userId: string,
    gameType: GameType,
    ruleConfig: GameRules,
  ): Promise<DefaultRules> {
    if (!(await this.rules.saveDefault(userId, gameType, { ...ruleConfig }))) {
      throw accountGone();
    }
    return { ruleConfig, custom: true };
  }

  /** Back to the standard rules for the caller's next rooms of this game. */
  async resetDefault(userId: string, gameType: GameType): Promise<DefaultRules> {
    if (!(await this.rules.saveDefault(userId, gameType, null))) {
      throw accountGone();
    }
    return { ruleConfig: standardRulesFor(gameType), custom: false };
  }
}
