/**
 * `pnpm db:seed` entry point (configured in prisma.config.ts). Seeds the demo data, see
 * seed/seed-demo.ts for what is written.
 */
import { config as loadEnv } from 'dotenv';
import { pino } from 'pino';
import { z } from 'zod';

import { resolveEnvFiles } from '../src/config/env-files';
import { createPrismaClient } from '../src/database/prisma-client';
import { seedDemo } from './seed/seed-demo';

const SeedEnvSchema = z.object({
  DATABASE_URL: z.url({ protocol: /^postgres(ql)?$/, error: 'must be a postgres:// URL' }),
});

async function main(): Promise<void> {
  const logger = pino({ name: 'seed' });
  loadEnv({ path: resolveEnvFiles(process.env.NODE_ENV, `${__dirname}/..`), quiet: true });
  const env = SeedEnvSchema.parse(process.env);

  const prisma = createPrismaClient(env.DATABASE_URL);
  try {
    const result = await seedDemo(prisma);
    logger.info(result, 'Demo data seeded');
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((error: unknown) => {
  // Only the message: a Zod error on DATABASE_URL must not print the URL (it holds a password).
  pino({ name: 'seed' }).error(error instanceof Error ? error.message : 'Seed failed');
  process.exitCode = 1;
});
