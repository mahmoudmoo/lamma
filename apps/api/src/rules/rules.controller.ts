import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Put } from '@nestjs/common';

import type { DefaultRules, RoomRules } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { RulesBodyDto } from './rules.dto';
import { RulesService } from './rules.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * House rules over REST (LAM-68). Changing a room's rules happens in its lobby (`room:setRules`);
 * these routes read the standard rules and keep the caller's own default for new rooms. Bodies are
 * validated by the global `ZodValidationPipe` (400 `VALIDATION_ERROR`).
 */
@Controller()
export class RulesController {
  constructor(private readonly rules: RulesService) {}

  /** 200 the standard rules confirmed in LAM-53 · 401. */
  @Get('rules/standard')
  standard(): RoomRules {
    return this.rules.standard();
  }

  /** 200 `{ ruleConfig, custom }`: the rules the caller's new rooms start with · 401. */
  @Get('me/default-rules')
  getDefault(@CurrentUser() principal: AuthPrincipal): Promise<DefaultRules> {
    return this.rules.defaultFor(principal.userId);
  }

  /** 200 `{ ruleConfig, custom: true }` · 400 · 401. */
  @Put('me/default-rules')
  @HttpCode(HttpStatus.OK)
  saveDefault(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: RulesBodyDto,
  ): Promise<DefaultRules> {
    return this.rules.saveDefault(principal.userId, body.ruleConfig);
  }

  /** 200 `{ ruleConfig: standard, custom: false }` · 401. */
  @Delete('me/default-rules')
  resetDefault(@CurrentUser() principal: AuthPrincipal): Promise<DefaultRules> {
    return this.rules.resetDefault(principal.userId);
  }
}
