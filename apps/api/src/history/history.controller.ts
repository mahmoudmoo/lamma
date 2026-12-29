import { Controller, Get, Param, Query } from '@nestjs/common';

import type { MatchDetail, MatchHistoryPage } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { ClientGames, type SupportedGames } from '../game/supported-games';
import { MatchHistoryQueryDto, MatchIdParamDto } from './history.dto';
import { HistoryService } from './history.service';

import type { AuthPrincipal } from '../auth/principal';

/** Match history over REST (LAM-62). Every route needs a signed-in player (global JWT guard). */
@Controller('matches')
export class HistoryController {
  constructor(private readonly history: HistoryService) {}

  /**
   * 200 the caller's finished matches, newest first, paged by `cursor` · 400 bad cursor. Matches of
   * every game are listed for every app: a row (players, places, totals) has the same shape in all.
   */
  @Get()
  list(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: MatchHistoryQueryDto,
  ): Promise<MatchHistoryPage> {
    return this.history.list(principal.userId, query);
  }

  /**
   * 200 the match round by round · 404 for anyone who did not play it · 409 `APP_UPDATE_REQUIRED`
   * for an app that can't show its game.
   */
  @Get(':id')
  get(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: MatchIdParamDto,
    @ClientGames() games: SupportedGames,
  ): Promise<MatchDetail> {
    return this.history.get(principal.userId, params.id, games);
  }
}
