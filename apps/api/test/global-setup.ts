import { execSync } from 'node:child_process';
import { join } from 'node:path';

import { PostgreSqlContainer, type StartedPostgreSqlContainer } from '@testcontainers/postgresql';

declare global {
  var __PG_CONTAINER__: StartedPostgreSqlContainer | undefined;
}

/**
 * Jest globalSetup for the integration suite: one Postgres 16 database per run, migrated once
 * with the committed migrations through `prisma migrate deploy` (exactly what production runs).
 *
 * Set TEST_DATABASE_URL to reuse an existing empty database instead (`pnpm db:test:up` starts one
 * on port 5443); otherwise a throwaway Testcontainers instance is started. The URL reaches the
 * test files through process.env, which Jest workers inherit.
 */
export default async function globalSetup(): Promise<void> {
  let url = process.env.TEST_DATABASE_URL;
  if (!url) {
    const container = await new PostgreSqlContainer('postgres:16')
      .withDatabase('lamma_test')
      .withUsername('lamma')
      .withPassword('lamma')
      .start();
    globalThis.__PG_CONTAINER__ = container;
    url = container.getConnectionUri();
  }

  execSync('pnpm exec prisma migrate deploy', {
    cwd: join(__dirname, '..'),
    env: { ...process.env, DATABASE_URL: url, DIRECT_URL: url },
    stdio: 'pipe',
  });
  process.env.TEST_DATABASE_URL = url;
}
