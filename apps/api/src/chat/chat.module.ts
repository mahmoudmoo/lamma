import { Module } from '@nestjs/common';

import { ChatGateway } from './chat.gateway';
import { ChatLimiter } from './chat.limiter';
import { ChatRepository } from './chat.repository';
import { ChatService } from './chat.service';

@Module({
  providers: [
    ChatRepository,
    ChatService,
    ChatGateway,
    { provide: ChatLimiter, useValue: new ChatLimiter() },
  ],
})
export class ChatModule {}
