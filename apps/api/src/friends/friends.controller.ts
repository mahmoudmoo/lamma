import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Query,
  Res,
} from '@nestjs/common';

import type {
  Friend,
  FriendRequest,
  SendFriendRequestResult,
  UserSearchResult,
} from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import {
  FriendRequestBoxQueryDto,
  FriendRequestIdParamDto,
  FriendUserIdParamDto,
  SendFriendRequestDto,
  UserSearchQueryDto,
} from './dto/friends.dto';
import { FriendsService } from './friends.service';

import type { AuthPrincipal } from '../auth/principal';
import type { Response } from 'express';

/**
 * Username search, friend requests and friends (LAM-51). Every route needs a signed-in player
 * (global JWT guard) and validates its input with Zod (400 `VALIDATION_ERROR`).
 */
@Controller()
export class FriendsController {
  constructor(private readonly friends: FriendsService) {}

  /** 200 up to 20 players · 400 prefix under 2 chars or outside the username alphabet · 429. */
  @Get('users/search')
  search(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: UserSearchQueryDto,
  ): Promise<UserSearchResult[]> {
    return this.friends.search(principal, query.q);
  }

  /** 201 `PENDING` · 200 `ACCEPTED` (they had asked you) · 400 self · 403 · 404 · 409. */
  @Post('friend-requests')
  async send(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: SendFriendRequestDto,
    @Res({ passthrough: true }) response: Response,
  ): Promise<SendFriendRequestResult> {
    const result = await this.friends.sendRequest(principal, body.toUserId);
    response.status(result.status === 'PENDING' ? HttpStatus.CREATED : HttpStatus.OK);
    return result;
  }

  /** 200 pending requests, newest first · 400 without a valid `box`. */
  @Get('friend-requests')
  listRequests(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: FriendRequestBoxQueryDto,
  ): Promise<FriendRequest[]> {
    return this.friends.listRequests(principal, query.box);
  }

  /** 200 the new friend · 404 unless it is a pending request sent to you. */
  @Post('friend-requests/:id/accept')
  @HttpCode(HttpStatus.OK)
  accept(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: FriendRequestIdParamDto,
  ): Promise<Friend> {
    return this.friends.accept(principal, params.id);
  }

  /** 204 · 404 unless it is a pending request sent to you. */
  @Post('friend-requests/:id/decline')
  @HttpCode(HttpStatus.NO_CONTENT)
  decline(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: FriendRequestIdParamDto,
  ): Promise<void> {
    return this.friends.decline(principal, params.id);
  }

  /** 204 cancels your pending request · 404 for anyone else's. */
  @Delete('friend-requests/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  cancel(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: FriendRequestIdParamDto,
  ): Promise<void> {
    return this.friends.cancel(principal, params.id);
  }

  /** 200 your friends, alphabetically. */
  @Get('friends')
  listFriends(@CurrentUser() principal: AuthPrincipal): Promise<Friend[]> {
    return this.friends.listFriends(principal);
  }

  /** 204 · 404 when not friends. */
  @Delete('friends/:userId')
  @HttpCode(HttpStatus.NO_CONTENT)
  removeFriend(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: FriendUserIdParamDto,
  ): Promise<void> {
    return this.friends.removeFriend(principal, params.userId);
  }
}
