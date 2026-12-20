import { FAKE_STORAGE_ORIGIN, FakeStorage } from './fake-storage.provider';
import { storageProviderFor } from './storage.module';
import { type BlobClient, VercelBlobStorage } from './vercel-blob-storage.provider';

import type { AppConfigService } from '../config/app-config.service';

function config(values: Record<string, string>): AppConfigService {
  const env = new Map(Object.entries(values));
  return { get: (key: string) => env.get(key) } as unknown as AppConfigService;
}

describe('FakeStorage', () => {
  it('keeps a copy of what was stored until it is deleted', async () => {
    const storage = new FakeStorage();
    const data = Buffer.from('pixels');

    const url = await storage.put('avatars/u/a.webp', data, 'image/webp');
    data.fill(0);

    expect(url).toBe(`${FAKE_STORAGE_ORIGIN}/avatars/u/a.webp`);
    expect(storage.read(url)).toEqual({ data: Buffer.from('pixels'), contentType: 'image/webp' });
    expect(storage.owns(url)).toBe(true);
    expect(storage.owns('https://elsewhere.example/a.webp')).toBe(false);
    await storage.delete(url);
    expect(storage.read(url)).toBeUndefined();
  });
});

describe('VercelBlobStorage', () => {
  const blobUrl = 'https://abc123.public.blob.vercel-storage.com/avatars/u/a.webp';

  function client() {
    const put = jest.fn().mockResolvedValue({ url: blobUrl });
    const del = jest.fn().mockResolvedValue(undefined);
    return { put, del, client: { put, del } as unknown as BlobClient };
  }

  it('uploads publicly under the exact key, never overwriting, cached for a year', async () => {
    const blob = client();
    const storage = new VercelBlobStorage('token-1', blob.client);
    const data = Buffer.from('pixels');

    await expect(storage.put('avatars/u/a.webp', data, 'image/webp')).resolves.toBe(blobUrl);
    expect(blob.put).toHaveBeenCalledWith('avatars/u/a.webp', data, {
      access: 'public',
      token: 'token-1',
      contentType: 'image/webp',
      addRandomSuffix: false,
      allowOverwrite: false,
      cacheControlMaxAge: 31_536_000,
    });
  });

  it('deletes with the token', async () => {
    const blob = client();
    await new VercelBlobStorage('token-1', blob.client).delete(blobUrl);
    expect(blob.del).toHaveBeenCalledWith(blobUrl, { token: 'token-1' });
  });

  it('owns only https URLs of a public Blob store', () => {
    const storage = new VercelBlobStorage('token-1', client().client);

    expect(storage.owns(blobUrl)).toBe(true);
    expect(storage.owns('http://abc123.public.blob.vercel-storage.com/a.webp')).toBe(false);
    expect(storage.owns('https://public.blob.vercel-storage.com.evil.example/a.webp')).toBe(false);
    expect(storage.owns('https://lh3.googleusercontent.com/a.jpg')).toBe(false);
    expect(storage.owns('not a url')).toBe(false);
  });
});

describe('storageProviderFor', () => {
  it('uses Vercel Blob only when chosen and given a token', () => {
    expect(
      storageProviderFor(config({ STORAGE_PROVIDER: 'vercel-blob', BLOB_READ_WRITE_TOKEN: 't' })),
    ).toBeInstanceOf(VercelBlobStorage);
    expect(storageProviderFor(config({ STORAGE_PROVIDER: 'fake' }))).toBeInstanceOf(FakeStorage);
    expect(storageProviderFor(config({ STORAGE_PROVIDER: 'vercel-blob' }))).toBeInstanceOf(
      FakeStorage,
    );
  });
});
