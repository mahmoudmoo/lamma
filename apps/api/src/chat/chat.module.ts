import { Module } from '@nestjs/common';

import { StickersModule } from '../stickers/stickers.module';
import { ChatGateway } from './chat.gateway';
import { ChatLimiter } from './chat.limiter';
import { ChatRepository } from './chat.repository';
import { ChatService } from './chat.service';

@Module({
  imports: [StickersModule],
  providers: [
    ChatRepository,
    ChatService,
    ChatGateway,
    { provide: ChatLimiter, useValue: new ChatLimiter() },
  ],
})
export class ChatModule {}
