import { Module } from '@nestjs/common';

import { StorageModule } from '../storage/storage.module';
import { StickerSendLimiter } from './sticker-send.limiter';
import { StickerUploadLimiter } from './sticker-upload.limiter';
import { StickersController } from './stickers.controller';
import { StickersRepository } from './stickers.repository';
import { StickersService } from './stickers.service';

@Module({
  imports: [StorageModule],
  controllers: [StickersController],
  providers: [
    StickersRepository,
    StickersService,
    { provide: StickerUploadLimiter, useValue: new StickerUploadLimiter() },
    { provide: StickerSendLimiter, useValue: new StickerSendLimiter() },
  ],
  exports: [StickersService, StickerSendLimiter],
})
export class StickersModule {}
