/**
 * Where uploaded files live. `VercelBlobStorage` in production, `FakeStorage` in tests and local
 * runs (STORAGE_PROVIDER). Keys are chosen by the API, never by the client.
 */
export abstract class StorageProvider {
  /** Stores `data` under `key` and returns its public URL. */
  abstract put(key: string, data: Buffer, contentType: string): Promise<string>;

  /** Removes a file this provider stored. Missing files are not an error. */
  abstract delete(url: string): Promise<void>;

  /** Whether `url` points into this store, so a file someone else hosts is never deleted. */
  abstract owns(url: string): boolean;
}
