import { Controller, Get } from '@nestjs/common';

import type { Me } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UsersService } from './users.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * The signed-in player's own profile. The user id always comes from the access token
 * (`@CurrentUser()`), so there is no way to address another account here.
 */
@Controller('me')
export class UsersController {
  constructor(private readonly users: UsersService) {}

  @Get()
  me(@CurrentUser() principal: AuthPrincipal): Promise<Me> {
    return this.users.me(principal);
  }
}
