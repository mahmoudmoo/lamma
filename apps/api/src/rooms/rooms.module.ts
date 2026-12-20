import { Module } from '@nestjs/common';

import { FriendsModule } from '../friends/friends.module';
import { MatchModule } from '../match/match.module';
import { PresenceModule } from '../presence/presence.module';
import { RulesModule } from '../rules/rules.module';
import { VoiceModule } from '../voice/voice.module';
import { LobbyLimiter } from './lobby.limiter';
import { RoomCodeGenerator } from './room-code';
import { RoomsController } from './rooms.controller';
import { RoomsEvents } from './rooms.events';
import { RoomsGateway } from './rooms.gateway';
import { RoomsRepository } from './rooms.repository';
import { RoomsService } from './rooms.service';

@Module({
  imports: [FriendsModule, MatchModule, PresenceModule, RulesModule, VoiceModule],
  controllers: [RoomsController],
  providers: [
    RoomsRepository,
    RoomsService,
    RoomsEvents,
    RoomsGateway,
    RoomCodeGenerator,
    { provide: LobbyLimiter, useValue: new LobbyLimiter() },
  ],
})
export class RoomsModule {}
