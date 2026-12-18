import { Injectable, UnauthorizedException } from '@nestjs/common';

import { ErrorCode, type Me } from '@lamma/shared';

import { toMe } from './to-me';
import { UsersRepository } from './users.repository';

import type { AuthPrincipal } from '../auth/principal';

/** The signed-in player's own account. */
@Injectable()
export class UsersService {
  constructor(private readonly users: UsersRepository) {}

  /**
   * The player behind the access token.
   *
   * @throws UnauthorizedException when the account no longer exists (deleted while a token was
   * still live): the client must sign in again, so 401 rather than 404.
   */
  async me(principal: AuthPrincipal): Promise<Me> {
    const user = await this.users.findById(principal.userId);
    if (!user) {
      throw new UnauthorizedException({
        code: ErrorCode.UNAUTHORIZED,
        message: 'Authentication required',
      });
    }
    return toMe(user);
  }
}
