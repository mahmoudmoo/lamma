import { del, put } from '@vercel/blob';

import { StorageProvider } from './storage.provider';

/** Public Blob URLs look like `https://<store>.public.blob.vercel-storage.com/<key>`. */
const BLOB_HOST_SUFFIX = '.public.blob.vercel-storage.com';

export interface BlobClient {
  put: typeof put;
  del: typeof del;
}

/**
 * Vercel Blob. The key already carries a random part (see `AvatarService`), so the SDK's own
 * suffix is off and an existing key is never overwritten. Files are cached for a year: a new
 * avatar gets a new key, so a cached old one is never shown in its place.
 */
export class VercelBlobStorage extends StorageProvider {
  constructor(
    private readonly token: string,
    private readonly client: BlobClient = { put, del },
  ) {
    super();
  }

  async put(key: string, data: Buffer, contentType: string): Promise<string> {
    const blob = await this.client.put(key, data, {
      access: 'public',
      token: this.token,
      contentType,
      addRandomSuffix: false,
      allowOverwrite: false,
      cacheControlMaxAge: 365 * 24 * 60 * 60,
    });
    return blob.url;
  }

  async delete(url: string): Promise<void> {
    await this.client.del(url, { token: this.token });
  }

  owns(url: string): boolean {
    try {
      const parsed = new URL(url);
      return parsed.protocol === 'https:' && parsed.hostname.endsWith(BLOB_HOST_SUFFIX);
    } catch {
      return false;
    }
  }
}
