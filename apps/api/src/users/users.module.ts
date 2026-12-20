import { Module } from '@nestjs/common';

import { AppConfigService } from '../config/app-config.service';
import { StorageModule } from '../storage/storage.module';
import { AvatarUploadLimiter } from './avatar/avatar-upload.limiter';
import { AvatarService } from './avatar/avatar.service';
import { UsersController } from './users.controller';
import { UsersRepository } from './users.repository';
import { UsersService } from './users.service';

@Module({
  imports: [StorageModule],
  controllers: [UsersController],
  providers: [
    UsersRepository,
    UsersService,
    AvatarService,
    {
      provide: AvatarUploadLimiter,
      inject: [AppConfigService],
      useFactory: (config: AppConfigService) =>
        new AvatarUploadLimiter(config.get('AVATAR_UPLOAD_RATE_LIMIT_PER_MINUTE')),
    },
  ],
  exports: [UsersRepository],
})
export class UsersModule {}
