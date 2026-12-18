import { PrismaPg } from '@prisma/adapter-pg';

import { PrismaClient, type Prisma } from '../generated/prisma/client';

/**
 * `pg` pool settings. `pg` itself waits forever for a free connection, which would turn pool
 * exhaustion into hung requests and hung socket handlers, so a wait limit is always set.
 */
export const POOL_OPTIONS = { max: 10, connectionTimeoutMillis: 10_000 } as const;

/** Prisma client options on the `pg` driver adapter (Prisma 7 requires a driver adapter). */
export function prismaClientOptions(connectionString: string): Prisma.PrismaClientOptions {
  return { adapter: new PrismaPg({ connectionString, ...POOL_OPTIONS }) };
}

/**
 * Builds a Prisma client for code that runs outside Nest (seed script, test helpers), so every
 * entry point talks to Postgres exactly like {@link PrismaService}.
 */
export function createPrismaClient(connectionString: string): PrismaClient {
  return new PrismaClient(prismaClientOptions(connectionString));
}
