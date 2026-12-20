import { VOICE_TOKEN_TTL_SECONDS, VoiceTokenSchema, voiceRoomName } from './voice';

describe('voice contract', () => {
  it('names one call per room and keeps tokens for an hour', () => {
    expect(voiceRoomName('abc')).toBe('lamma-abc');
    expect(VOICE_TOKEN_TTL_SECONDS).toBe(3600);
  });

  it('describes a token answer', () => {
    const token = {
      url: 'wss://lamma.livekit.cloud',
      token: 'jwt',
      roomName: 'lamma-abc',
      expiresAt: '2026-12-18T19:00:00.000Z',
    };
    expect(VoiceTokenSchema.parse(token)).toEqual(token);
    expect(VoiceTokenSchema.safeParse({ ...token, token: '' }).success).toBe(false);
    expect(VoiceTokenSchema.safeParse({ ...token, expiresAt: 'soon' }).success).toBe(false);
  });
});
