import { JwtService } from '@nestjs/jwt';

import { LiveKitVoiceProvider } from './livekit-voice.provider';

const CREDENTIALS = {
  url: 'wss://lamma.livekit.cloud',
  apiKey: 'APIkey',
  apiSecret: 'live-secret-live-secret-live-secret',
};
const NOW = Date.parse('2026-12-18T18:00:00.000Z');

function setup(status = 200) {
  const fetchImpl = jest.fn().mockResolvedValue({ ok: status < 300, status });
  const provider = new LiveKitVoiceProvider(CREDENTIALS, fetchImpl, () => NOW);
  const read = (token: string) =>
    new JwtService({ secret: CREDENTIALS.apiSecret }).verify<Record<string, unknown>>(token, {
      ignoreNotBefore: true,
      clockTimestamp: NOW / 1000,
    });
  return { fetchImpl, provider, read };
}

describe('LiveKitVoiceProvider', () => {
  it('grants one player audio in one call for the given time, and nothing else', async () => {
    const { provider, read } = setup();
    const { url, token, expiresAt } = await provider.issueToken({
      roomName: 'lamma-r1',
      identity: 'u1',
      ttlSeconds: 3600,
    });

    expect(url).toBe(CREDENTIALS.url);
    expect(expiresAt).toEqual(new Date(NOW + 3600 * 1000));
    expect(read(token)).toEqual({
      iss: 'APIkey',
      sub: 'u1',
      jti: 'u1',
      nbf: NOW / 1000,
      exp: NOW / 1000 + 3600,
      iat: NOW / 1000,
      video: {
        room: 'lamma-r1',
        roomJoin: true,
        canPublish: true,
        canSubscribe: true,
        canPublishData: false,
        canPublishSources: ['microphone'],
      },
    });
  });

  it('removes a participant through the server API with a short-lived admin token', async () => {
    const { fetchImpl, provider, read } = setup();
    await provider.removeParticipant('lamma-r1', 'u1');

    const [url, init] = fetchImpl.mock.calls[0] as [string, RequestInit];
    expect(url).toBe('https://lamma.livekit.cloud/twirp/livekit.RoomService/RemoveParticipant');
    expect(init).toMatchObject({
      method: 'POST',
      body: JSON.stringify({ room: 'lamma-r1', identity: 'u1' }),
    });
    const headers = init.headers as Record<string, string>;
    expect(headers['content-type']).toBe('application/json');
    const admin = read(headers.authorization?.replace('Bearer ', '') ?? '');
    expect(admin).toMatchObject({
      iss: 'APIkey',
      exp: NOW / 1000 + 60,
      video: { room: 'lamma-r1', roomAdmin: true },
    });
  });

  it('talks plain HTTP to a local ws:// server', async () => {
    const fetchImpl = jest.fn().mockResolvedValue({ ok: true, status: 200 });
    await new LiveKitVoiceProvider(
      { ...CREDENTIALS, url: 'ws://localhost:7880' },
      fetchImpl,
    ).removeParticipant('lamma-r1', 'u1');
    expect(fetchImpl).toHaveBeenCalledWith(
      'http://localhost:7880/twirp/livekit.RoomService/RemoveParticipant',
      expect.anything() as unknown,
    );
  });

  it('accepts a player who already left and reports any other refusal', async () => {
    await expect(setup(404).provider.removeParticipant('lamma-r1', 'u1')).resolves.toBeUndefined();
    await expect(setup(500).provider.removeParticipant('lamma-r1', 'u1')).rejects.toThrow(
      'LiveKit refused to remove a participant (HTTP 500)',
    );
  });
});
