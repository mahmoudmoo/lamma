import { Module } from '@nestjs/common';

import { AppConfigService } from '../config/app-config.service';
import { FakeStorage } from './fake-storage.provider';
import { StorageProvider } from './storage.provider';
import { VercelBlobStorage } from './vercel-blob-storage.provider';

/** Picks the store from STORAGE_PROVIDER; the env schema already checked the Blob token. */
export function storageProviderFor(config: AppConfigService): StorageProvider {
  const token = config.get('BLOB_READ_WRITE_TOKEN');
  if (config.get('STORAGE_PROVIDER') === 'vercel-blob' && token !== undefined) {
    return new VercelBlobStorage(token);
  }
  return new FakeStorage();
}

@Module({
  providers: [
    { provide: StorageProvider, inject: [AppConfigService], useFactory: storageProviderFor },
  ],
  exports: [StorageProvider],
})
export class StorageModule {}
