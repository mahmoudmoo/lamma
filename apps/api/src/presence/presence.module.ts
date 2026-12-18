import { Module } from '@nestjs/common';

import { PresenceGateway } from './presence.gateway';
import { PresenceRepository } from './presence.repository';
import { DEFAULT_PRESENCE_GRACE, PresenceService } from './presence.service';

@Module({
  providers: [PresenceRepository, PresenceService, PresenceGateway, DEFAULT_PRESENCE_GRACE],
  exports: [PresenceService],
})
export class PresenceModule {}
