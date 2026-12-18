import { randomUUID } from 'node:crypto';

import {
  BadRequestException,
  HttpException,
  HttpStatus,
  Injectable,
  Logger,
  PayloadTooLargeException,
  UnauthorizedException,
  UnsupportedMediaTypeException,
} from '@nestjs/common';

import { AVATAR_MAX_BYTES, type AvatarUploadResult, ErrorCode } from '@lamma/shared';

import { StorageProvider } from '../../storage/storage.provider';
import { UsersRepository } from '../users.repository';
import { UnreadableImageError, sniffImageType, toAvatarWebp } from './avatar-image';
import { AvatarUploadLimiter } from './avatar-upload.limiter';

import type { AuthPrincipal } from '../../auth/principal';

const UNSUPPORTED = {
  code: ErrorCode.UNSUPPORTED_MEDIA_TYPE,
  message: 'Upload a JPEG, PNG, WebP or GIF image',
};

/** The signed-in player's profile picture. */
@Injectable()
export class AvatarService {
  private readonly logger = new Logger(AvatarService.name);

  constructor(
    private readonly users: UsersRepository,
    private readonly storage: StorageProvider,
    private readonly limiter: AvatarUploadLimiter,
  ) {}

  /**
   * Checks, re-encodes and stores a new avatar, then removes the one it replaces.
   *
   * The stored key is `avatars/<userId>/<random>.webp`: random so it can't be guessed or
   * overwritten, and new on every upload so caches never serve the old picture under the new URL.
   *
   * @throws 400 without a file · 413 `PAYLOAD_TOO_LARGE` over 2 MB · 415 `UNSUPPORTED_MEDIA_TYPE`
   * when the bytes are not a JPEG, PNG, WebP or GIF that decodes · 429 `RATE_LIMITED` past
   * 10 uploads/min.
   */
  async upload(principal: AuthPrincipal, data: Buffer | undefined): Promise<AvatarUploadResult> {
    if (!this.limiter.tryAcquire(principal.userId)) {
      throw new HttpException(
        { code: ErrorCode.RATE_LIMITED, message: 'Too many uploads, try again in a minute' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    if (data === undefined || data.length === 0) {
      throw new BadRequestException({
        code: ErrorCode.BAD_REQUEST,
        message: 'Attach the picture as the "file" field',
      });
    }
    // Multer already stops at the limit; this keeps the rule true if the route ever changes.
    if (data.length > AVATAR_MAX_BYTES) {
      throw new PayloadTooLargeException({
        code: ErrorCode.PAYLOAD_TOO_LARGE,
        message: 'The picture must be 2 MB or smaller',
      });
    }
    const type = sniffImageType(data);
    if (type === null) {
      throw new UnsupportedMediaTypeException(UNSUPPORTED);
    }
    let webp: Buffer;
    try {
      webp = await toAvatarWebp(data, type);
    } catch (error) {
      if (error instanceof UnreadableImageError) {
        throw new UnsupportedMediaTypeException(UNSUPPORTED);
      }
      throw error;
    }

    const key = `avatars/${principal.userId}/${randomUUID()}.webp`;
    const avatarUrl = await this.storage.put(key, webp, 'image/webp');
    const replaced = await this.users.replaceAvatarUrl(principal.userId, avatarUrl);
    if (replaced === null) {
      await this.removeFile(avatarUrl);
      throw this.unauthorized();
    }
    await this.removeFile(replaced.previous);
    return { avatarUrl };
  }

  /** Goes back to the initials avatar and removes the stored file. Idempotent. */
  async remove(principal: AuthPrincipal): Promise<void> {
    const replaced = await this.users.replaceAvatarUrl(principal.userId, null);
    if (replaced === null) {
      throw this.unauthorized();
    }
    await this.removeFile(replaced.previous);
  }

  /**
   * Best effort: the profile already points at the new picture, so a storage hiccup must not fail
   * the request. Files hosted elsewhere (say, a Google profile photo) are never touched.
   */
  private async removeFile(url: string | null): Promise<void> {
    if (url === null || !this.storage.owns(url)) {
      return;
    }
    try {
      await this.storage.delete(url);
    } catch (error) {
      this.logger.warn({ err: error }, 'Could not delete an old avatar file');
    }
  }

  private unauthorized(): UnauthorizedException {
    return new UnauthorizedException({
      code: ErrorCode.UNAUTHORIZED,
      message: 'Authentication required',
    });
  }
}
