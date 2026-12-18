import { Controller, Get, Param, Query } from '@nestjs/common';

import type { MatchDetail, MatchHistoryPage } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { MatchHistoryQueryDto, MatchIdParamDto } from './history.dto';
import { HistoryService } from './history.service';

import type { AuthPrincipal } from '../auth/principal';

/** Match history over REST (LAM-62). Every route needs a signed-in player (global JWT guard). */
@Controller('matches')
export class HistoryController {
  constructor(private readonly history: HistoryService) {}

  /** 200 the caller's finished matches, newest first, paged by `cursor` · 400 bad cursor. */
  @Get()
  list(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: MatchHistoryQueryDto,
  ): Promise<MatchHistoryPage> {
    return this.history.list(principal.userId, query);
  }

  /** 200 the match round by round · 404 for anyone who did not play it. */
  @Get(':id')
  get(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: MatchIdParamDto,
  ): Promise<MatchDetail> {
    return this.history.get(principal.userId, params.id);
  }
}
