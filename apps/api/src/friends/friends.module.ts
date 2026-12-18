import { Module } from '@nestjs/common';

import { AppConfigService } from '../config/app-config.service';
import { PresenceModule } from '../presence/presence.module';
import { FriendsController } from './friends.controller';
import { FriendsNotifier } from './friends.notifier';
import { FriendsRepository } from './friends.repository';
import { FriendsService } from './friends.service';
import { UserSearchLimiter } from './user-search.limiter';

@Module({
  imports: [PresenceModule],
  controllers: [FriendsController],
  providers: [
    FriendsRepository,
    FriendsService,
    FriendsNotifier,
    {
      provide: UserSearchLimiter,
      inject: [AppConfigService],
      useFactory: (config: AppConfigService) =>
        new UserSearchLimiter(config.get('SEARCH_RATE_LIMIT_PER_MINUTE')),
    },
  ],
  exports: [FriendsRepository, FriendsNotifier],
})
export class FriendsModule {}
