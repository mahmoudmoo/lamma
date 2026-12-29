import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Put, Query } from '@nestjs/common';

import type { DefaultRules, GameRules } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { GameTypeQueryDto, RulesBodyDto } from './rules.dto';
import { RulesService } from './rules.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * House rules over REST (LAM-68). Changing a room's rules happens in its lobby (`room:setRules`);
 * these routes read the standard rules and keep the caller's own default for new rooms. Bodies are
 * validated by the global `ZodValidationPipe` (400 `VALIDATION_ERROR`).
 *
 * Rules belong to a game: every route takes an optional `gameType` (LAM-71; Estimation when missing,
 * as in older apps) and refuses an unknown one.
 */
@Controller()
export class RulesController {
  constructor(private readonly rules: RulesService) {}

  /** 200 the game's standard rules (Estimation's: confirmed in LAM-53) · 400 · 401. */
  @Get('rules/standard')
  standard(@Query() query: GameTypeQueryDto): GameRules {
    return this.rules.standard(query.gameType);
  }

  /** 200 `{ ruleConfig, custom }`: the rules the caller's new rooms start with · 400 · 401. */
  @Get('me/default-rules')
  getDefault(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: GameTypeQueryDto,
  ): Promise<DefaultRules> {
    return this.rules.defaultFor(principal.userId, query.gameType);
  }

  /** 200 `{ ruleConfig, custom: true }` · 400 · 401. */
  @Put('me/default-rules')
  @HttpCode(HttpStatus.OK)
  saveDefault(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: RulesBodyDto,
  ): Promise<DefaultRules> {
    return this.rules.saveDefault(principal.userId, body.gameType, body.ruleConfig);
  }

  /** 200 `{ ruleConfig: standard, custom: false }` · 400 · 401. */
  @Delete('me/default-rules')
  resetDefault(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: GameTypeQueryDto,
  ): Promise<DefaultRules> {
    return this.rules.resetDefault(principal.userId, query.gameType);
  }
}
