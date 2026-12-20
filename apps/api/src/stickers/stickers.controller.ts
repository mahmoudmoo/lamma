import {
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';

import { STICKER_FIELD, STICKER_MAX_BYTES, type Sticker, type StickerList } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { StickerIdParamDto } from './dto';
import { StickersService } from './stickers.service';

import type { AuthPrincipal } from '../auth/principal';

interface UploadedSticker {
  buffer: Buffer;
}

@Controller('stickers')
export class StickersController {
  constructor(private readonly stickers: StickersService) {}

  /** 200 the built-in pack, mine and my friends' · 401. */
  @Get()
  list(@CurrentUser() principal: AuthPrincipal): Promise<StickerList> {
    return this.stickers.list(principal.userId);
  }

  /**
   * 201 the new sticker · 400 without a file · 401 · 409 `STICKER_QUOTA_EXCEEDED` · 413 over
   * 2 MB · 415 not a PNG, WebP or GIF · 429.
   */
  @Post()
  @UseInterceptors(
    FileInterceptor(STICKER_FIELD, {
      limits: { fileSize: STICKER_MAX_BYTES, files: 1, fields: 0, parts: 1 },
    }),
  )
  upload(
    @CurrentUser() principal: AuthPrincipal,
    @UploadedFile() file: UploadedSticker | undefined,
  ): Promise<Sticker> {
    return this.stickers.upload(principal.userId, file?.buffer);
  }

  /** 201 my copy · 401 · 404 not visible to me or built-in · 409 `STICKER_QUOTA_EXCEEDED`. */
  @Post(':id/save')
  save(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: StickerIdParamDto,
  ): Promise<Sticker> {
    return this.stickers.save(principal.userId, params.id);
  }

  /** 204 · 401 · 404 for any sticker I don't own. */
  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: StickerIdParamDto,
  ): Promise<void> {
    return this.stickers.remove(principal.userId, params.id);
  }
}
