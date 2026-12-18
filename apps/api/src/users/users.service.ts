import {
  ConflictException,
  HttpException,
  HttpStatus,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';

import {
  ErrorCode,
  type Me,
  type UpdateProfileBody,
  USERNAME_CHANGE_COOLDOWN_DAYS,
  type UsernameAvailability,
  UsernameSchema,
  UsernameUnavailableReason,
  isReservedUsername,
} from '@lamma/shared';

import { toMe } from './to-me';
import { UsernameTakenError, UsersRepository } from './users.repository';

import type { AuthPrincipal } from '../auth/principal';

const DAY_MS = 24 * 60 * 60 * 1000;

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
    return toMe(await this.requireUser(principal.userId));
  }

  /**
   * Live check behind the onboarding field. A malformed name is an answer (`INVALID`), not a 400:
   * the client asks while the player is still typing. The caller's own current name counts as
   * available, so re-saving a profile never reports a clash with yourself.
   *
   * Only signed-in players can ask (global JWT guard), so this cannot be used to enumerate
   * accounts anonymously; the global per-IP throttle bounds it for everyone else.
   */
  async usernameAvailability(principal: AuthPrincipal, raw: string): Promise<UsernameAvailability> {
    const parsed = UsernameSchema.safeParse(raw);
    if (!parsed.success) {
      return { available: false, reason: UsernameUnavailableReason.INVALID };
    }
    if (isReservedUsername(parsed.data)) {
      return { available: false, reason: UsernameUnavailableReason.RESERVED };
    }
    if (await this.users.isUsernameTaken(parsed.data, principal.userId)) {
      return { available: false, reason: UsernameUnavailableReason.TAKEN };
    }
    return { available: true };
  }

  /**
   * Sets the username and display name (onboarding, later edits).
   *
   * Rules: the first pick is free; changing an existing username is allowed once per
   * {@link USERNAME_CHANGE_COOLDOWN_DAYS} days (stops players impersonating a friend right after
   * being added). Keeping the same username and only renaming the display name is always allowed.
   *
   * @throws ConflictException 409 `USERNAME_TAKEN` · HttpException 429 `USERNAME_COOLDOWN`.
   */
  async updateProfile(principal: AuthPrincipal, body: UpdateProfileBody): Promise<Me> {
    const current = await this.requireUser(principal.userId);
    const changesExistingUsername =
      current.username !== null && current.username.toLowerCase() !== body.username;

    if (changesExistingUsername && current.usernameChangedAt) {
      const allowedAt =
        current.usernameChangedAt.getTime() + USERNAME_CHANGE_COOLDOWN_DAYS * DAY_MS;
      if (Date.now() < allowedAt) {
        throw new HttpException(
          {
            code: ErrorCode.USERNAME_COOLDOWN,
            message: `The username can be changed once every ${USERNAME_CHANGE_COOLDOWN_DAYS} days`,
          },
          HttpStatus.TOO_MANY_REQUESTS,
        );
      }
    }

    try {
      const updated = await this.users.updateProfile(principal.userId, {
        username: body.username,
        displayName: body.displayName,
        ...(changesExistingUsername ? { usernameChangedAt: new Date() } : {}),
      });
      return toMe(updated);
    } catch (error) {
      if (error instanceof UsernameTakenError) {
        throw new ConflictException({
          code: ErrorCode.USERNAME_TAKEN,
          message: 'This username is already taken',
        });
      }
      throw error;
    }
  }

  private async requireUser(userId: string) {
    const user = await this.users.findById(userId);
    if (!user) {
      throw new UnauthorizedException({
        code: ErrorCode.UNAUTHORIZED,
        message: 'Authentication required',
      });
    }
    return user;
  }
}
