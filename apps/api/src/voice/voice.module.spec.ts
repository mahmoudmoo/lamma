import { FakeVoiceProvider } from './fake-voice.provider';
import { LiveKitVoiceProvider } from './livekit-voice.provider';
import { voiceProviderFor } from './voice.module';

import type { AppConfigService } from '../config/app-config.service';

function config(values: Record<string, string | undefined>) {
  const map = new Map(Object.entries(values));
  return { get: (key: string) => map.get(key) } as unknown as AppConfigService;
}

const LIVEKIT = {
  LIVEKIT_URL: 'wss://lamma.livekit.cloud',
  LIVEKIT_API_KEY: 'APIkey',
  LIVEKIT_API_SECRET: 'live-secret-live-secret-live-secret',
};

describe('voiceProviderFor', () => {
  it('uses LiveKit only when it is chosen and configured', () => {
    const live = voiceProviderFor(config({ VOICE_PROVIDER: 'livekit', ...LIVEKIT }));
    expect(live).toBeInstanceOf(LiveKitVoiceProvider);
    expect(live).not.toBeInstanceOf(FakeVoiceProvider);

    expect(voiceProviderFor(config({ VOICE_PROVIDER: 'fake', ...LIVEKIT }))).toBeInstanceOf(
      FakeVoiceProvider,
    );
    expect(
      voiceProviderFor(
        config({ VOICE_PROVIDER: 'livekit', ...LIVEKIT, LIVEKIT_API_KEY: undefined }),
      ),
    ).toBeInstanceOf(FakeVoiceProvider);
  });
});
