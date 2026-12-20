import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  Put,
  Query,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';

import {
  AVATAR_FIELD,
  AVATAR_MAX_BYTES,
  type AvatarUploadResult,
  type Me,
  type UsernameAvailability,
} from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { AvatarService } from './avatar/avatar.service';
import { UpdateProfileDto, UsernameAvailabilityQueryDto } from './dto/users.dto';
import { UsersService } from './users.service';

import type { AuthPrincipal } from '../auth/principal';

/** The part of Multer's in-memory file the API reads; the client's name and type are ignored. */
interface UploadedPicture {
  buffer: Buffer;
}

/**
 * The signed-in player's own profile. The user id always comes from the access token
 * (`@CurrentUser()`), so there is no way to address another account here. Bodies and queries are
 * validated by the global `ZodValidationPipe` (400 `VALIDATION_ERROR`).
 */
@Controller()
export class UsersController {
  constructor(
    private readonly users: UsersService,
    private readonly avatars: AvatarService,
  ) {}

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

  /**
   * 200 `{ avatarUrl }` · 400 without a file · 401 · 413 `PAYLOAD_TOO_LARGE` over 2 MB ·
   * 415 `UNSUPPORTED_MEDIA_TYPE` · 429 `RATE_LIMITED`. Multipart, one `file` field. Multer keeps
   * the file in memory and stops reading past 2 MB, so a huge upload never fills the disk.
   */
  @Post('me/avatar')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(
    FileInterceptor(AVATAR_FIELD, {
      limits: { fileSize: AVATAR_MAX_BYTES, files: 1, fields: 0, parts: 1 },
    }),
  )
  uploadAvatar(
    @CurrentUser() principal: AuthPrincipal,
    @UploadedFile() file: UploadedPicture | undefined,
  ): Promise<AvatarUploadResult> {
    return this.avatars.upload(principal, file?.buffer);
  }

  /** 204 · 401. Back to the initials avatar. */
  @Delete('me/avatar')
  @HttpCode(HttpStatus.NO_CONTENT)
  removeAvatar(@CurrentUser() principal: AuthPrincipal): Promise<void> {
    return this.avatars.remove(principal);
  }
}
