import { Module } from '@nestjs/common';

import { AppConfigService } from '../config/app-config.service';
import { FakeVoiceProvider } from './fake-voice.provider';
import { LiveKitVoiceProvider } from './livekit-voice.provider';
import { VoiceController } from './voice.controller';
import { VoiceProvider } from './voice.provider';
import { VoiceRepository } from './voice.repository';
import { VoiceService } from './voice.service';

/** Picks the provider from VOICE_PROVIDER; the env schema already checked LiveKit's settings. */
export function voiceProviderFor(config: AppConfigService): VoiceProvider {
  const url = config.get('LIVEKIT_URL');
  const apiKey = config.get('LIVEKIT_API_KEY');
  const apiSecret = config.get('LIVEKIT_API_SECRET');
  if (
    config.get('VOICE_PROVIDER') === 'livekit' &&
    url !== undefined &&
    apiKey !== undefined &&
    apiSecret !== undefined
  ) {
    return new LiveKitVoiceProvider({ url, apiKey, apiSecret });
  }
  return new FakeVoiceProvider();
}

@Module({
  controllers: [VoiceController],
  providers: [
    VoiceRepository,
    { provide: VoiceProvider, inject: [AppConfigService], useFactory: voiceProviderFor },
    {
      provide: VoiceService,
      inject: [VoiceProvider, VoiceRepository],
      useFactory: (provider: VoiceProvider, members: VoiceRepository) =>
        new VoiceService(provider, members),
    },
  ],
  exports: [VoiceService],
})
export class VoiceModule {}
