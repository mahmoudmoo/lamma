import { FakeVoiceProvider } from './fake-voice.provider';
import { LiveKitVoiceProvider } from './livekit-voice.provider';
import { voiceProviderFor, voiceServiceFor } from './voice.module';

import type { AppConfigService } from '../config/app-config.service';
import type { VoiceRepository } from './voice.repository';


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

describe('voiceServiceFor', () => {
  const members = { isMember: () => Promise.resolve(true) } as unknown as VoiceRepository;
  const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const ME = '11111111-1111-4111-8111-111111111111';

  it('says voice is not set up in production without LiveKit', async () => {
    const prod = config({ NODE_ENV: 'production', VOICE_PROVIDER: 'fake' });
    const service = voiceServiceFor(voiceProviderFor(prod), members, prod);
    await expect(service.token(ME, ROOM)).rejects.toMatchObject({
      response: { code: 'VOICE_NOT_CONFIGURED' },
    });
  });

  it('keeps the fake provider working locally, and LiveKit in production', async () => {
    const local = config({ NODE_ENV: 'development', VOICE_PROVIDER: 'fake' });
    await expect(
      voiceServiceFor(voiceProviderFor(local), members, local).token(ME, ROOM),
    ).resolves.toMatchObject({ url: 'wss://voice.invalid' });
    const live = config({ NODE_ENV: 'production', VOICE_PROVIDER: 'livekit', ...LIVEKIT });
    await expect(
      voiceServiceFor(voiceProviderFor(live), members, live).token(ME, ROOM),
    ).resolves.toMatchObject({ url: 'wss://lamma.livekit.cloud' });
  });
});
