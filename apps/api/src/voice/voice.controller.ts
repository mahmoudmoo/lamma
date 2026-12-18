import { Controller, HttpCode, HttpStatus, Param, Post } from '@nestjs/common';

import { type VoiceToken } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { RoomIdParamDto } from '../rooms/dto/rooms.dto';
import { VoiceService } from './voice.service';

import type { AuthPrincipal } from '../auth/principal';

@Controller()
export class VoiceController {
  constructor(private readonly voice: VoiceService) {}

  /** A token for the room's call, to its seated players only. */
  @Post('rooms/:id/voice-token')
  @HttpCode(HttpStatus.OK)
  token(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: RoomIdParamDto,
  ): Promise<VoiceToken> {
    return this.voice.token(principal.userId, params.id);
  }
}
