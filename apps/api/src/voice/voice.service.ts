import { Injectable, Logger, NotFoundException, ServiceUnavailableException } from '@nestjs/common';

import { ErrorCode, VOICE_TOKEN_TTL_SECONDS, voiceRoomName, type VoiceToken } from '@lamma/shared';

import { VoiceProvider } from './voice.provider';
import { VoiceRepository } from './voice.repository';

/**
 * The table's voice call (LAM-64). Tokens go only to players seated in an open room, last one
 * hour and open only that room's call. Bots have no seat owner, so they never get one. Whoever
 * loses their seat (leaves, is kicked or is replaced) is dropped from the call at once.
 */
@Injectable()
export class VoiceService {
  private readonly logger = new Logger(VoiceService.name);

  constructor(
    private readonly provider: VoiceProvider,
    private readonly members: VoiceRepository,
    /** False in production without LiveKit: the fake provider's tokens open no call anywhere. */
    private readonly available = true,
  ) {}

  /** @throws NotFoundException for a stranger, the same as for a missing room. */
  async token(userId: string, roomId: string): Promise<VoiceToken> {
    if (!(await this.members.isMember(roomId, userId))) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Room not found' });
    }
    if (!this.available) {
      // Say so plainly, so the app shows "not set up" instead of retrying a call that can't exist.
      throw new ServiceUnavailableException({
        code: ErrorCode.VOICE_NOT_CONFIGURED,
        message: 'Voice chat is not set up on this server',
      });
    }
    const roomName = voiceRoomName(roomId);
    const { url, token, expiresAt } = await this.provider.issueToken({
      roomName,
      identity: userId,
      ttlSeconds: VOICE_TOKEN_TTL_SECONDS,
    });
    return { url, token, roomName, expiresAt: expiresAt.toISOString() };
  }

  /** Not awaited by callers: the seat change is committed, and a voice hiccup must not undo it. */
  drop(userId: string, roomId: string): void {
    this.provider.removeParticipant(voiceRoomName(roomId), userId).catch((error: unknown) => {
      this.logger.warn({ err: error, roomId }, 'Could not remove a player from the voice call');
    });
  }
}
