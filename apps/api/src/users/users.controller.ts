import { Body, Controller, Get, HttpCode, HttpStatus, Put, Query } from '@nestjs/common';

import type { Me, UsernameAvailability } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UpdateProfileDto, UsernameAvailabilityQueryDto } from './dto/users.dto';
import { UsersService } from './users.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * The signed-in player's own profile. The user id always comes from the access token
 * (`@CurrentUser()`), so there is no way to address another account here. Bodies and queries are
 * validated by the global `ZodValidationPipe` (400 `VALIDATION_ERROR`).
 */
@Controller()
export class UsersController {
  constructor(private readonly users: UsersService) {}

  @Get('me')
  me(@CurrentUser() principal: AuthPrincipal): Promise<Me> {
    return this.users.me(principal);
  }

  /** 200 `{ available, reason? }` · 400 without `u` · 401. */
  @Get('users/username-available')
  usernameAvailable(
    @CurrentUser() principal: AuthPrincipal,
    @Query() query: UsernameAvailabilityQueryDto,
  ): Promise<UsernameAvailability> {
    return this.users.usernameAvailability(principal, query.u);
  }

  /** 200 user · 400 · 401 · 409 `USERNAME_TAKEN` · 429 `USERNAME_COOLDOWN`. */
  @Put('me/profile')
  @HttpCode(HttpStatus.OK)
  updateProfile(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: UpdateProfileDto,
  ): Promise<Me> {
    return this.users.updateProfile(principal, body);
  }
}
