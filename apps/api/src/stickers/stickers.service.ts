import { randomUUID } from 'node:crypto';

import {
  BadRequestException,
  ConflictException,
  HttpException,
  HttpStatus,
  Injectable,
  Logger,
  NotFoundException,
  PayloadTooLargeException,
  UnsupportedMediaTypeException,
} from '@nestjs/common';

import {
  ErrorCode,
  STICKER_MAX_BYTES,
  STICKER_QUOTA,
  type Sticker,
  type StickerList,
} from '@lamma/shared';

import { StorageProvider } from '../storage/storage.provider';
import { UnreadableImageError } from '../users/avatar/avatar-image';
import { sniffStickerType, toStickerWebp } from './sticker-image';
import { StickerUploadLimiter } from './sticker-upload.limiter';
import { StickersRepository, type StickerRecord } from './stickers.repository';

const UNSUPPORTED = {
  code: ErrorCode.UNSUPPORTED_MEDIA_TYPE,
  message: 'Upload a PNG, WebP or GIF image',
};

function notFound(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Sticker not found' });
}

/**
 * Stickers (LAM-65): the built-in pack, the player's own (uploaded or saved from the chat, 50 at
 * most) and their friends'. A player can see and send exactly those.
 */
@Injectable()
export class StickersService {
  private readonly logger = new Logger(StickersService.name);

  constructor(
    private readonly stickers: StickersRepository,
    private readonly storage: StorageProvider,
    private readonly limiter: StickerUploadLimiter,
  ) {}

  async list(userId: string): Promise<StickerList> {
    const [builtIn, mine, friendIds] = await Promise.all([
      this.stickers.builtIn(),
      this.stickers.ownedBy([userId]),
      this.stickers.friendIds(userId),
    ]);
    return { builtIn, mine, friends: await this.stickers.ownedBy(friendIds) };
  }

  /** The sticker when the player may see it (built-in, theirs or a friend's), else null. */
  async visible(userId: string, id: string): Promise<StickerRecord | null> {
    const sticker = await this.stickers.find(id);
    if (sticker === null) {
      return null;
    }
    if (sticker.ownerId === null || sticker.ownerId === userId) {
      return sticker.key !== null || sticker.ownerId === userId ? sticker : null;
    }
    const friends = await this.stickers.friendIds(userId);
    return friends.includes(sticker.ownerId) ? sticker : null;
  }

  /**
   * Checks, re-encodes and stores a custom sticker under `stickers/<userId>/<random>.webp`.
   *
   * @throws 400 without a file · 409 `STICKER_QUOTA_EXCEEDED` at 50 · 413 over 2 MB · 415 when the
   * bytes are not a PNG, WebP or GIF that decodes · 429 past 10 uploads a minute.
   */
  async upload(userId: string, data: Buffer | undefined): Promise<Sticker> {
    if (!this.limiter.tryAcquire(userId)) {
      throw new HttpException(
        { code: ErrorCode.RATE_LIMITED, message: 'Too many uploads, try again in a minute' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    if (data === undefined || data.length === 0) {
      throw new BadRequestException({
        code: ErrorCode.BAD_REQUEST,
        message: 'Attach the sticker as the "file" field',
      });
    }
    if (data.length > STICKER_MAX_BYTES) {
      throw new PayloadTooLargeException({
        code: ErrorCode.PAYLOAD_TOO_LARGE,
        message: 'The sticker must be 2 MB or smaller',
      });
    }
    await this.requireQuota(userId);
    const type = sniffStickerType(data);
    if (type === null) {
      throw new UnsupportedMediaTypeException(UNSUPPORTED);
    }
    let image;
    try {
      image = await toStickerWebp(data, type);
    } catch (error) {
      if (error instanceof UnreadableImageError) {
        throw new UnsupportedMediaTypeException(UNSUPPORTED);
      }
      throw error;
    }
    const url = await this.storage.put(
      `stickers/${userId}/${randomUUID()}.webp`,
      image.data,
      'image/webp',
    );
    return this.stickers.create(userId, url, image.animated);
  }

  /**
   * "Save to my stickers": a copy of a sticker the player can see, sharing its file.
   *
   * @throws 404 for a sticker they can't see or a built-in one · 409 `STICKER_QUOTA_EXCEEDED`.
   */
  async save(userId: string, id: string): Promise<Sticker> {
    const sticker = await this.visible(userId, id);
    if (sticker === null || sticker.url === null) {
      throw notFound();
    }
    await this.requireQuota(userId);
    return this.stickers.create(userId, sticker.url, sticker.animated);
  }

  /**
   * Deletes the player's own sticker, and its file once no saved copy shows it. Chat messages that
   * carried it stay, without the sticker.
   *
   * @throws 404 for any sticker they don't own.
   */
  async remove(userId: string, id: string): Promise<void> {
    const deleted = await this.stickers.deleteOwned(userId, id);
    if (deleted === null) {
      throw notFound();
    }
    const url = deleted.url;
    if (url === null || !this.storage.owns(url) || (await this.stickers.urlInUse(url))) {
      return;
    }
    try {
      await this.storage.delete(url);
    } catch (error) {
      this.logger.warn({ err: error }, 'Could not delete a sticker file');
    }
  }

  private async requireQuota(userId: string): Promise<void> {
    if ((await this.stickers.countOwned(userId)) >= STICKER_QUOTA) {
      throw new ConflictException({
        code: ErrorCode.STICKER_QUOTA_EXCEEDED,
        message: `You can keep ${STICKER_QUOTA} stickers; delete one first`,
      });
    }
  }
}
