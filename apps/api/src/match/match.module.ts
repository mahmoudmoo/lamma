import { Module } from '@nestjs/common';

import { PresenceModule } from '../presence/presence.module';
import { MatchEvents } from './match.events';
import { MatchGateway } from './match.gateway';
import { MatchLimiter } from './match.limiter';
import { MatchRepository } from './match.repository';
import { MatchService } from './match.service';
import { DEFAULT_MATCH_RANDOMNESS, DEFAULT_MATCH_TIMING } from './match.tokens';

@Module({
  imports: [PresenceModule],
  providers: [
    MatchRepository,
    MatchEvents,
    MatchService,
    MatchGateway,
    { provide: MatchLimiter, useValue: new MatchLimiter() },
    DEFAULT_MATCH_TIMING,
    DEFAULT_MATCH_RANDOMNESS,
  ],
  exports: [MatchService],
})
export class MatchModule {}
