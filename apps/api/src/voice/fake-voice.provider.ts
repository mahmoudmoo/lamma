import { Logger } from '@nestjs/common';

import { LiveKitVoiceProvider } from './livekit-voice.provider';

/** A public, made-up key pair: tokens signed with it open nothing anywhere. */
export const FAKE_VOICE_CREDENTIALS = {
  url: 'wss://voice.invalid',
  apiKey: 'fake-voice-key',
  apiSecret: 'fake-voice-secret-fake-voice-secret',
} as const;

/**
 * `VOICE_PROVIDER=fake`: real LiveKit-shaped tokens (so tests can read their grants) for a server
 * that doesn't exist, and removals that only log. Used locally, in CI, and until the LiveKit
 * project exists.
 */
export class FakeVoiceProvider extends LiveKitVoiceProvider {
  private readonly logger = new Logger(FakeVoiceProvider.name);

  constructor(now?: () => number) {
    super(FAKE_VOICE_CREDENTIALS, fetch, now);
  }

  override removeParticipant(roomName: string, identity: string): Promise<void> {
    this.logger.debug({ roomName, identity }, 'Fake voice: participant removed');
    return Promise.resolve();
  }
}
