import { config as loadEnv } from 'dotenv';
import { defineConfig, env } from 'prisma/config';

import { resolveEnvFiles } from './src/config/env-files';

// Same dotenv lookup as the API (apps/api/.env -> .env -> .env.example outside production), so
// `pnpm db:*` works on a fresh clone. Real process env always wins.
loadEnv({ path: resolveEnvFiles(process.env.NODE_ENV, __dirname), quiet: true });

export default defineConfig({
  schema: 'prisma/schema.prisma',
  migrations: {
    path: 'prisma/migrations',
    // `pnpm db:seed` (prisma db seed): idempotent demo data, see prisma/seed/seed-demo.ts.
    seed: 'tsx prisma/seed.ts',
  },
  datasource: {
    // The CLI (migrate, studio) prefers DIRECT_URL: on Neon, DATABASE_URL is the pooled endpoint
    // the app uses, while migrations need a direct session (advisory locks, DDL). Locally both are
    // the same database, so DIRECT_URL is optional. The running API never reads it.
    url: process.env.DIRECT_URL ?? env('DATABASE_URL'),
  },
});
