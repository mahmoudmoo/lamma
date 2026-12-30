import { Logger, NotFoundException, ServiceUnavailableException } from '@nestjs/common';

import { FakeVoiceProvider } from './fake-voice.provider';
import { VoiceProvider } from './voice.provider';
import { VoiceService } from './voice.service';

import type { VoiceRepository } from './voice.repository';

const ME = '11111111-1111-4111-8111-111111111111';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const NOW = Date.parse('2026-12-18T18:00:00.000Z');

class StubProvider extends VoiceProvider {
  issueToken = jest.fn().mockResolvedValue({
    url: 'wss://voice.example',
    token: 'jwt',
    expiresAt: new Date(NOW + 3600 * 1000),
  });
  removeParticipant = jest.fn().mockResolvedValue(undefined);
}

function setup() {
  const provider = new StubProvider();
  const members = { isMember: jest.fn().mockResolvedValue(true) };
  const service = new VoiceService(provider, members as unknown as VoiceRepository);
  return { provider, members, service };
}

describe('VoiceService', () => {
  it("issues a member an hour's token for the room's call", async () => {
    const { provider, members, service } = setup();
    await expect(service.token(ME, ROOM)).resolves.toEqual({
      url: 'wss://voice.example',
      token: 'jwt',
      roomName: `lamma-${ROOM}`,
      expiresAt: '2026-12-18T19:00:00.000Z',
    });
    expect(members.isMember).toHaveBeenCalledWith(ROOM, ME);
    expect(provider.issueToken).toHaveBeenCalledWith({
      roomName: `lamma-${ROOM}`,
      identity: ME,
      ttlSeconds: 3600,
    });
  });

  it('says voice is not set up, without a token, when the server has no voice service', async () => {
    const provider = new StubProvider();
    const members = { isMember: jest.fn().mockResolvedValue(true) };
    const service = new VoiceService(provider, members as unknown as VoiceRepository, false);
    const refusal = service.token(ME, ROOM);
    await expect(refusal).rejects.toBeInstanceOf(ServiceUnavailableException);
    await expect(refusal).rejects.toMatchObject({
      response: { code: 'VOICE_NOT_CONFIGURED' },
    });
    expect(provider.issueToken).not.toHaveBeenCalled();
    // A stranger still learns nothing about the room.
    members.isMember.mockResolvedValue(false);
    await expect(service.token(ME, ROOM)).rejects.toBeInstanceOf(NotFoundException);
  });

  it("answers a stranger as if the room didn't exist", async () => {
    const { provider, members, service } = setup();
    members.isMember.mockResolvedValue(false);
    await expect(service.token(ME, ROOM)).rejects.toBeInstanceOf(NotFoundException);
    expect(provider.issueToken).not.toHaveBeenCalled();
  });

  it('drops a player from the call without waiting, and only logs a failure', async () => {
    const { provider, service } = setup();
    const warn = jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    provider.removeParticipant
      .mockResolvedValueOnce(undefined)
      .mockRejectedValueOnce(new Error('down'));

    service.drop(ME, ROOM);
    service.drop(ME, ROOM);
    await new Promise((resolve) => setImmediate(resolve));

    expect(provider.removeParticipant).toHaveBeenCalledWith(`lamma-${ROOM}`, ME);
    expect(warn).toHaveBeenCalledTimes(1);
    warn.mockRestore();
  });

  it('works end to end with the fake provider, which removes nobody', async () => {
    const debug = jest.spyOn(Logger.prototype, 'debug').mockImplementation(() => undefined);
    const fake = new FakeVoiceProvider(() => NOW);
    const service = new VoiceService(fake, {
      isMember: () => Promise.resolve(true),
    } as unknown as VoiceRepository);

    await expect(service.token(ME, ROOM)).resolves.toMatchObject({
      url: 'wss://voice.invalid',
      expiresAt: '2026-12-18T19:00:00.000Z',
    });
    await expect(fake.removeParticipant(`lamma-${ROOM}`, ME)).resolves.toBeUndefined();
    expect(debug).toHaveBeenCalled();
    debug.mockRestore();
  });
});
