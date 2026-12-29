import { createPrismaClient } from '../src/database/prisma-client';
import { appIdle } from './app-idle';

import type { PrismaClient } from '../src/generated/prisma/client';
import type { INestApplication } from '@nestjs/common';

/** URL of the migrated test database prepared by global-setup.ts. */
export function testDatabaseUrl(): string {
  const url = process.env.TEST_DATABASE_URL;
  if (!url) {
    throw new Error('TEST_DATABASE_URL is not set - run through `pnpm test:integration`');
  }
  return url;
}

/**
 * Empties every application table (keeps `_prisma_migrations`). Tables are read from the catalog,
 * so new models are covered without touching this helper.
 */
export async function truncateAll(prisma: PrismaClient): Promise<void> {
  const tables = await prisma.$queryRaw<{ tablename: string }[]>`
    SELECT tablename FROM pg_tables
    WHERE schemaname = 'public' AND tablename <> '_prisma_migrations'`;
  if (tables.length === 0) {
    return;
  }
  const list = tables.map(({ tablename }) => `"public"."${tablename}"`).join(', ');
  // Table names come from pg_catalog, not from input.
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE ${list} RESTART IDENTITY CASCADE`);
}

/**
 * Registers Jest hooks for a test file that uses the database: an empty database before each
 * test and a closed pool after the file. Call at the top of a `describe`.
 *
 * A file that boots the API passes `app`, so the hooks wait for the app's in-flight work
 * ({@link appIdle}) before emptying the tables, and again before the file's own `afterAll` closes it.
 */
export function useTestDatabase(app?: () => INestApplication | undefined): {
  readonly prisma: PrismaClient;
} {
  let prisma: PrismaClient | undefined;

  beforeAll(() => {
    prisma = createPrismaClient(testDatabaseUrl());
  });

  const idle = async (): Promise<void> => {
    const running = app?.();
    if (prisma && running) {
      await appIdle(running, prisma);
    }
  };

  beforeEach(async () => {
    await idle();
    if (prisma) {
      await truncateAll(prisma);
    }
  });

  afterAll(async () => {
    await idle();
    await prisma?.$disconnect();
  });

  return {
    get prisma(): PrismaClient {
      if (!prisma) {
        throw new Error('useTestDatabase(): prisma is only available inside hooks and tests');
      }
      return prisma;
    },
  };
}
