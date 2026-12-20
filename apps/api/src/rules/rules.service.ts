import { Injectable, Logger, UnauthorizedException } from '@nestjs/common';

import {
  DEFAULT_ROOM_RULES,
  ErrorCode,
  RoomRulesSchema,
  type DefaultRules,
  type RoomRules,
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
 * starts with their group's rules.
 */
@Injectable()
export class RulesService {
  private readonly logger = new Logger(RulesService.name);

  constructor(private readonly rules: RulesRepository) {}

  standard(): RoomRules {
    return DEFAULT_ROOM_RULES;
  }

  /**
   * The rules a player's new rooms start with: their saved default, else the standard rules. A
   * saved default that no longer validates (the bounds changed since) falls back to the standard
   * rules rather than blocking the player from opening a room.
   *
   * @throws UnauthorizedException when the account no longer exists.
   */
  async defaultFor(userId: string): Promise<DefaultRules> {
    const stored = await this.rules.defaultOf(userId);
    if (stored === undefined) {
      throw accountGone();
    }
    if (stored === null) {
      return { ruleConfig: DEFAULT_ROOM_RULES, custom: false };
    }
    const parsed = RoomRulesSchema.safeParse(stored);
    if (!parsed.success) {
      this.logger.warn({ userId }, 'A saved default rule set no longer validates; using standard');
      return { ruleConfig: DEFAULT_ROOM_RULES, custom: false };
    }
    return { ruleConfig: parsed.data, custom: true };
  }

  /** Saves the caller's default; already validated by `RulesBodySchema`. */
  async saveDefault(userId: string, ruleConfig: RoomRules): Promise<DefaultRules> {
    if (!(await this.rules.saveDefault(userId, { ...ruleConfig }))) {
      throw accountGone();
    }
    return { ruleConfig, custom: true };
  }

  /** Back to the standard rules for the caller's next rooms. */
  async resetDefault(userId: string): Promise<DefaultRules> {
    if (!(await this.rules.saveDefault(userId, null))) {
      throw accountGone();
    }
    return { ruleConfig: DEFAULT_ROOM_RULES, custom: false };
  }
}
