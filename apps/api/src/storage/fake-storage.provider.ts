import { StorageProvider } from './storage.provider';

/** Made-up host: nothing resolves it, which is the point (no network in tests). */
export const FAKE_STORAGE_ORIGIN = 'https://storage.lamma.invalid';

interface StoredFile {
  data: Buffer;
  contentType: string;
}

/** Keeps files in memory. Lets tests read back exactly what the API stored. */
export class FakeStorage extends StorageProvider {
  private readonly files = new Map<string, StoredFile>();

  put(key: string, data: Buffer, contentType: string): Promise<string> {
    const url = `${FAKE_STORAGE_ORIGIN}/${key}`;
    this.files.set(url, { data: Buffer.from(data), contentType });
    return Promise.resolve(url);
  }

  delete(url: string): Promise<void> {
    this.files.delete(url);
    return Promise.resolve();
  }

  owns(url: string): boolean {
    return url.startsWith(`${FAKE_STORAGE_ORIGIN}/`);
  }

  /** Test helper: the stored file, or undefined once deleted. */
  read(url: string): StoredFile | undefined {
    return this.files.get(url);
  }

  /** Test helper: how many files are stored. */
  get size(): number {
    return this.files.size;
  }
}
