import { HttpException, HttpStatus } from '@nestjs/common';
import sharp from 'sharp';

import { AVATAR_MAX_BYTES, ErrorCode } from '@lamma/shared';

import { FAKE_STORAGE_ORIGIN, FakeStorage } from '../../storage/fake-storage.provider';
import { AvatarUploadLimiter } from './avatar-upload.limiter';
import { AvatarService } from './avatar.service';

import type { UsersRepository } from '../users.repository';

interface Replaced {
  previous: string | null;
}

const ME = '00000000-0000-4000-8000-000000000001';

function setup(previous: string | null = null) {
  const storage = new FakeStorage();
  let current = previous;
  const users = {
    replaceAvatarUrl: jest.fn((_id: string, url: string | null): Promise<Replaced | null> => {
      const replaced = { previous: current };
      current = url;
      return Promise.resolve(replaced);
    }),
  };
  const limiter = new AvatarUploadLimiter(10);
  const service = new AvatarService(users as unknown as UsersRepository, storage, limiter);
  return { storage, users, limiter, service, principal: { userId: ME } };
}

const png = () =>
  sharp({ create: { width: 300, height: 300, channels: 3, background: '#E2A33B' } })
    .png()
    .toBuffer();

async function rejection(promise: Promise<unknown>) {
  const error = await promise.then(
    () => {
      throw new Error('expected a rejection');
    },
    (caught: unknown) => caught,
  );
  expect(error).toBeInstanceOf(HttpException);
  const http = error as HttpException;
  return { status: http.getStatus(), body: http.getResponse() as { code: string } };
}

describe('AvatarService.upload', () => {
  it('stores a WebP under a random key of the player and saves its URL', async () => {
    const { service, storage, users, principal } = setup();

    const { avatarUrl } = await service.upload(principal, await png());

    const prefix = `${FAKE_STORAGE_ORIGIN}/avatars/${ME}/`;
    expect(avatarUrl.startsWith(prefix)).toBe(true);
    expect(avatarUrl.slice(prefix.length)).toMatch(/^[0-9a-f-]{36}\.webp$/);
    expect(storage.read(avatarUrl)?.contentType).toBe('image/webp');
    expect(users.replaceAvatarUrl).toHaveBeenCalledWith(ME, avatarUrl);
    const second = await service.upload(principal, await png());
    expect(second.avatarUrl).not.toBe(avatarUrl);
  });

  it('deletes the picture it replaces', async () => {
    const { service, storage, principal } = setup();
    const first = await service.upload(principal, await png());

    await service.upload(principal, await png());

    expect(storage.read(first.avatarUrl)).toBeUndefined();
    expect(storage.size).toBe(1);
  });

  it('never deletes a picture hosted elsewhere', async () => {
    const { service, storage, principal } = setup('https://lh3.googleusercontent.com/me.jpg');
    const deleteSpy = jest.spyOn(storage, 'delete');

    await service.upload(principal, await png());

    expect(deleteSpy).not.toHaveBeenCalled();
  });

  it('still succeeds when the old file cannot be deleted', async () => {
    const { service, storage, principal } = setup();
    await service.upload(principal, await png());
    jest.spyOn(storage, 'delete').mockRejectedValueOnce(new Error('storage down'));

    await expect(service.upload(principal, await png())).resolves.toHaveProperty('avatarUrl');
  });

  it('400 without a file', async () => {
    const { service, principal } = setup();

    expect(await rejection(service.upload(principal, undefined))).toMatchObject({
      status: HttpStatus.BAD_REQUEST,
      body: { code: ErrorCode.BAD_REQUEST },
    });
    expect((await rejection(service.upload(principal, Buffer.alloc(0)))).status).toBe(400);
  });

  it('413 over 2 MB', async () => {
    const { service, principal } = setup();
    const big = Buffer.concat([await png(), Buffer.alloc(AVATAR_MAX_BYTES)]);

    expect(await rejection(service.upload(principal, big))).toMatchObject({
      status: HttpStatus.PAYLOAD_TOO_LARGE,
      body: { code: ErrorCode.PAYLOAD_TOO_LARGE },
    });
  });

  it('415 for a file that is not an image, or not a readable one', async () => {
    const { service, storage, principal } = setup();
    const expected = {
      status: HttpStatus.UNSUPPORTED_MEDIA_TYPE,
      body: { code: ErrorCode.UNSUPPORTED_MEDIA_TYPE },
    };

    expect(await rejection(service.upload(principal, Buffer.from('%PDF-1.7')))).toMatchObject(
      expected,
    );
    const cut = (await png()).subarray(0, 60);
    expect(await rejection(service.upload(principal, cut))).toMatchObject(expected);
    expect(storage.size).toBe(0);
  });

  it('429 past the per-player budget, before reading the file', async () => {
    const { service, limiter, principal } = setup();
    const acquire = jest.spyOn(limiter, 'tryAcquire').mockReturnValue(false);

    expect(await rejection(service.upload(principal, undefined))).toMatchObject({
      status: HttpStatus.TOO_MANY_REQUESTS,
      body: { code: ErrorCode.RATE_LIMITED },
    });
    expect(acquire).toHaveBeenCalledWith(ME);
  });

  it('401 and no stored file when the account is gone', async () => {
    const { service, storage, users, principal } = setup();
    users.replaceAvatarUrl.mockResolvedValueOnce(null);

    expect((await rejection(service.upload(principal, await png()))).status).toBe(401);
    expect(storage.size).toBe(0);
  });

  it('rethrows an unexpected failure as is', async () => {
    const { service, storage, principal } = setup();
    jest.spyOn(storage, 'put').mockRejectedValueOnce(new Error('storage down'));

    await expect(service.upload(principal, await png())).rejects.toThrow('storage down');
  });
});

describe('AvatarService.remove', () => {
  it('clears the URL and deletes the file', async () => {
    const { service, storage, users, principal } = setup();
    const { avatarUrl } = await service.upload(principal, await png());

    await service.remove(principal);

    expect(users.replaceAvatarUrl).toHaveBeenLastCalledWith(ME, null);
    expect(storage.read(avatarUrl)).toBeUndefined();
    await expect(service.remove(principal)).resolves.toBeUndefined();
  });

  it('401 when the account is gone', async () => {
    const { service, users, principal } = setup();
    users.replaceAvatarUrl.mockResolvedValueOnce(null);

    expect((await rejection(service.remove(principal))).status).toBe(401);
  });
});
